FROM eclipse-temurin:21-jdk-alpine AS build

WORKDIR /workspace

#Copiar dependencias y dar permisos de ejecucion al mvnw
COPY .mvn/ .mvn/
COPY mvnw pom.xml ./

RUN chmod +x mvnw && ./mvnw -B dependency:go-offline

#Copiar codigo y compilarlo
COPY src/ src/
RUN ./mvnw -B package -DskipTests

#---------------------------
FROM eclipse-temurin:21-jre-alpine

#Instalar los parches de seguridad de Alpine
RUN apk upgrade --no-cache

RUN addgroup -S -g 10001 app-group && adduser -S -u 10001 -G app-group app

WORKDIR /app

COPY --from=build /workspace/target/*.jar ./
USER 10001:10001

EXPOSE 8080

ENTRYPOINT ["java", "-jar", "/app/devops_excercise-0.0.1-SNAPSHOT.jar"]