FROM maven:3.9.11-eclipse-temurin-21 AS build
WORKDIR /app
COPY pom.xml ./
RUN mvn -B dependency:go-offline
COPY src src
RUN mvn -B -DskipTests package

FROM eclipse-temurin:21-jre
WORKDIR /app
RUN groupadd --system syncspace && useradd --system --gid syncspace syncspace
COPY --from=build --chown=syncspace:syncspace /app/target/syncspace-backend-0.1.0.jar /app/syncspace.jar
USER syncspace
EXPOSE 8080
ENTRYPOINT ["java","-jar","/app/syncspace.jar"]
