# yaaa Backend

Ruby API for yaaa, built with Roda, Sequel, Puma, and PostgreSQL.

## Stack

- **Roda**: routing
- **Sequel**: ORM, migrations, and the `pg_json` extension for JSONB
- **PostgreSQL**: database, run with Docker Compose
- **Puma**: app server
- **Zeitwerk**: autoloads `app/`, `lib/middleware/`, and `routes/`
- **BCrypt**: password hashing
- **Blueprinter**: JSON serializers

## Requirements

- Ruby
- Bundler
- Docker or Podman with Compose (optional for db)

## Setup

1. Start PostgreSQL from the project root:

   ```sh
   docker compose up -d
   ```

2. Install gems:

   ```sh
   cd apps/backend
   bundle install
   ```

3. Create `.env` in `apps/backend/` (copy from `.env.example`):

   ```sh
   cp .env.example .env
   ```

4. Run migrations:

   ```sh
   bundle exec rake db:migrate
   ```

5. Not Implemented yet, (Optional) Seed starter data:

   ```sh
   bundle exec rake db:seed
   ```

6. Start the server:

   ```sh
   bundle exec puma -C config/puma.rb
   ```

   The API runs on `http://localhost:3000` by default.

## Project layout

```
apps/backend/
├── app.rb                  # Roda app and top-level routes (/api/...)
├── config.ru               # Rack entry point: loads gems, DB, Zeitwerk
├── config/
│   ├── database.rb         # DB connection and Sequel plugins
│   └── puma.rb             # Puma server settings
├── app/
│   ├── controllers/        # Request handling (AuthController, UserController)
│   ├── models/             # Sequel models (User)
│   ├── serializers/        # Blueprinter JSON output
│   └── services/           # Business logic (Users::CreateService, Auth::*Service)
├── lib/
│   └── middleware/         # Rack middleware (Authenticate)
├── routes/                 # Roda route classes (AuthRoutes, UserRoutes)
├── db/migrations/          # Sequel migrations
└── Rakefile                # Rake tasks
```

Naming rule for Zeitwerk: the file name must match the constant. `user_controller.rb` defines `UserController`, `auth_routes.rb` defines `AuthRoutes`. Don't use `require_relative` for files inside the autoloaded directories.
