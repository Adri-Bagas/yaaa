FROM ruby:3.4-slim AS build
RUN apt-get update && apt-get install -y --no-install-recommends build-essential libpq-dev && rm -rf /var/lib/apt/lists/*
WORKDIR /app
ENV BUNDLE_WITHOUT=development BUNDLE_DEPLOYMENT=1 BUNDLE_PATH=/usr/local/bundle
COPY Gemfile Gemfile.lock ./
# Windows checkouts have CRLF line endings, which frozen Bundler treats as a changed lockfile
RUN sed -i 's/\r$//' Gemfile Gemfile.lock \
  && gem install bundler -v "$(awk '/BUNDLED WITH/ {getline; print $1}' Gemfile.lock)" \
  && bundle install

FROM ruby:3.4-slim
RUN apt-get update && apt-get install -y --no-install-recommends libpq5 && rm -rf /var/lib/apt/lists/* \
  && useradd --create-home app
WORKDIR /app
ENV RACK_ENV=production BUNDLE_WITHOUT=development BUNDLE_DEPLOYMENT=1 BUNDLE_PATH=/usr/local/bundle PORT=3000
COPY --from=build /usr/local/bundle /usr/local/bundle
COPY --chown=app . .
USER app
EXPOSE 3000
# Run migrations separately: docker run --rm --env-file .env <image> bundle exec rake db:migrate
CMD ["bundle", "exec", "puma", "-C", "config/puma.rb"]
