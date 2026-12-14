package storage

import (
	"comms/storage/sqlcgen"
	"context"
	"database/sql"
	_ "embed"
	"fmt"
	"net/url"
	"os"
	"path/filepath"
	"time"

	_ "modernc.org/sqlite"
)

//go:embed migrations.sql
var migrationsSQL string

// DB wraps split SQLite Write (single writer) and Read (WAL concurrent readers) pools
// along with type-safe sqlcgen.Queries handles.
type DB struct {
	Write  *sql.DB
	Read   *sql.DB
	WriteQ *sqlcgen.Queries
	ReadQ  *sqlcgen.Queries
}

// Open initializes the SQLite database in WAL mode and runs embedded migrations.
func Open(path string) (*DB, error) {
	isMemory := path == ":memory:"
	if !isMemory {
		dir := filepath.Dir(path)
		if dir != "." && dir != "" {
			if err := os.MkdirAll(dir, 0o755); err != nil {
				return nil, fmt.Errorf("storage: create db dir: %w", err)
			}
		}
	}

	dsn := buildDSN(path, isMemory)

	writeDB, err := sql.Open("sqlite", dsn)
	if err != nil {
		return nil, fmt.Errorf("storage: open write db: %w", err)
	}
	writeDB.SetMaxOpenConns(1)

	var readDB *sql.DB
	if isMemory {
		// In-memory DBs must share the exact single connection to see the same state.
		readDB = writeDB
	} else {
		readDB, err = sql.Open("sqlite", dsn)
		if err != nil {
			_ = writeDB.Close()
			return nil, fmt.Errorf("storage: open read db: %w", err)
		}
		readDB.SetMaxOpenConns(8)
	}

	db := &DB{
		Write:  writeDB,
		Read:   readDB,
		WriteQ: sqlcgen.New(writeDB),
		ReadQ:  sqlcgen.New(readDB),
	}
	if err := db.migrate(); err != nil {
		_ = db.Close()
		return nil, err
	}
	return db, nil
}

// WithTx runs fn inside a serialized SQLite write transaction using sqlcgen.Queries.
func (db *DB) WithTx(ctx context.Context, fn func(q *sqlcgen.Queries) error) error {
	tx, err := db.Write.BeginTx(ctx, nil)
	if err != nil {
		return fmt.Errorf("storage: begin tx: %w", err)
	}
	defer func() {
		if p := recover(); p != nil {
			_ = tx.Rollback()
			panic(p)
		}
	}()

	if err := fn(db.WriteQ.WithTx(tx)); err != nil {
		_ = tx.Rollback()
		return err
	}
	if err := tx.Commit(); err != nil {
		return fmt.Errorf("storage: commit tx: %w", err)
	}
	return nil
}

func buildDSN(path string, isMemory bool) string {
	q := url.Values{}
	q.Add("_pragma", "busy_timeout(5000)")
	q.Add("_pragma", "foreign_keys(ON)")
	q.Add("_pragma", "synchronous(NORMAL)")
	if !isMemory {
		q.Add("_pragma", "journal_mode(WAL)")
		return fmt.Sprintf("file:%s?%s", path, q.Encode())
	}
	return fmt.Sprintf("file:%s?mode=memory&cache=shared&%s", path, q.Encode())
}

func (db *DB) migrate() error {
	tx, err := db.Write.Begin()
	if err != nil {
		return fmt.Errorf("storage: begin migration tx: %w", err)
	}
	defer func() { _ = tx.Rollback() }()

	if _, err := tx.Exec(migrationsSQL); err != nil {
		return fmt.Errorf("storage: exec migrations: %w", err)
	}
	if _, err := tx.Exec(
		`INSERT OR IGNORE INTO schema_migrations (version, applied_at) VALUES (1, ?)`,
		time.Now().UTC().Format(time.RFC3339),
	); err != nil {
		return fmt.Errorf("storage: record migration version: %w", err)
	}
	if err := tx.Commit(); err != nil {
		return fmt.Errorf("storage: commit migrations: %w", err)
	}
	return nil
}

// Ping verifies both write and read handles are responsive.
func (db *DB) Ping(ctx context.Context) error {
	if err := db.Write.PingContext(ctx); err != nil {
		return err
	}
	if db.Read != db.Write {
		return db.Read.PingContext(ctx)
	}
	return nil
}

// Close closes both read and write pools cleanly.
func (db *DB) Close() error {
	var firstErr error
	if db.Read != nil && db.Read != db.Write {
		if err := db.Read.Close(); err != nil {
			firstErr = err
		}
	}
	if db.Write != nil {
		if err := db.Write.Close(); err != nil && firstErr == nil {
			firstErr = err
		}
	}
	return firstErr
}
