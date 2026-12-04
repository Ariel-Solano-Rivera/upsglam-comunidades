FROM gradle:8.14.3-jdk21 AS build
WORKDIR /workspace
COPY backend/settings.gradle backend/build.gradle ./
RUN gradle --no-daemon dependencies
COPY backend/src ./src
RUN gradle --no-daemon clean test bootJar

FROM eclipse-temurin:21-jre-noble
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --system --uid 10001 --create-home spring
WORKDIR /app
COPY --from=build /workspace/build/libs/upsglam-backend-1.0.0.jar app.jar
USER spring
EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=4s --start-period=30s --retries=4 \
  CMD ["curl", "--fail", "--silent", "http://127.0.0.1:8080/actuator/health/readiness"]
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75", "-jar", "/app/app.jar"]
