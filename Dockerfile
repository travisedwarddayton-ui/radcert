# Multi-stage build for Flutter Web on Firebase App Hosting
# Stage 1: Build Flutter web app
FROM ghcr.io/cirruslabs/flutter:3.35.4 AS build

# Set working directory
WORKDIR /app

# Copy Flutter project files
COPY pubspec.yaml pubspec.lock ./
COPY lib ./lib
COPY web ./web
COPY assets ./assets
COPY android ./android

# Get dependencies
RUN flutter pub get

# Build Flutter web app
RUN flutter build web --release \
    --dart-define=flutter.inspector.structuredErrors=false \
    --dart-define=debugShowCheckedModeBanner=false

# Stage 2: Serve with lightweight web server
FROM nginx:alpine

# Copy built web files from build stage
COPY --from=build /app/build/web /usr/share/nginx/html

# Copy nginx configuration for Flutter routing
RUN echo 'server { \
    listen 8080; \
    server_name _; \
    root /usr/share/nginx/html; \
    index index.html; \
    location / { \
        try_files $uri $uri/ /index.html; \
    } \
    # Enable CORS \
    add_header Access-Control-Allow-Origin *; \
    add_header X-Frame-Options ALLOWALL; \
    # Cache static assets \
    location ~* \.(js|css|png|jpg|jpeg|gif|ico|svg|wasm|data|json)$ { \
        expires 1y; \
        add_header Cache-Control "public, immutable"; \
    } \
}' > /etc/nginx/conf.d/default.conf

# Expose port 8080 (Firebase App Hosting default)
EXPOSE 8080

# Start nginx
CMD ["nginx", "-g", "daemon off;"]
