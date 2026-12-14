# Local preview image of the HadirKu frontend, served as a static SPA by nginx.
# The shipped app is the Tauri desktop/mobile build. The API URL is baked in at build time:
# --build-arg VITE_API_URL=https://api.example.sch.id/api
FROM oven/bun:1 AS build
WORKDIR /app
COPY package.json bun.lock ./
RUN bun install --frozen-lockfile
COPY . .
ARG VITE_API_URL=http://localhost:3000/api
ENV VITE_API_URL=$VITE_API_URL
RUN bun run build

FROM nginx:1.27-alpine
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/build /usr/share/nginx/html
EXPOSE 80
