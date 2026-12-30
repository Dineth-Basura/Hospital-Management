# The whole system in one image: the website is built with Flutter and served by the Spring Boot server.
FROM debian:bookworm-slim AS web
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils && rm -rf /var/lib/apt/lists/*
RUN git clone -q --depth 1 --branch 3.50.1 https://github.com/flutter/flutter.git /flutter
ENV PATH="/flutter/bin:${PATH}"
RUN git config --global --add safe.directory /flutter && flutter config --no-analytics && flutter precache --web
WORKDIR /src
COPY frontend/pubspec.yaml frontend/pubspec.lock ./
RUN flutter pub get
COPY frontend/ ./
RUN flutter build web --release --no-web-resources-cdn --web-content-hash && find build/web -name '*.map' -delete

FROM maven:3.9-eclipse-temurin-21 AS server
WORKDIR /src
COPY backend/pom.xml ./
COPY backend/src ./src
RUN mvn -q -B -DskipTests package && java -Djarmode=tools -jar target/hms-backend-1.0.0.jar extract --destination /out

FROM eclipse-temurin:21-jre
RUN useradd --system --create-home hms
WORKDIR /app/backend
COPY --from=server /out/ ./
COPY --from=web /src/build/web /app/web
RUN mkdir -p uploads && chown hms uploads
USER hms
ENV HMS_WEB_DIR=/app/web HMS_UPLOAD_DIR=/app/backend/uploads
# Sized for a 512 MB server.
ENV JAVA_TOOL_OPTIONS="-Xmx200m -Xss512k -XX:MaxMetaspaceSize=180m -XX:ReservedCodeCacheSize=48m -XX:+UseSerialGC -XX:TieredStopAtLevel=1"
EXPOSE 8080
CMD ["java", "-jar", "hms-backend-1.0.0.jar"]
