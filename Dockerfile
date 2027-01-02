FROM eclipse-temurin:25-jdk-alpine AS notice
COPY railway/Notice.java /src/Notice.java
RUN javac --release 21 -d /out /src/Notice.java

FROM tolgee/tolgee:v3.271.0
COPY --from=notice /out/ /opt/railway/
COPY railway/entrypoint.sh /opt/railway/entrypoint.sh
ENTRYPOINT ["/opt/railway/entrypoint.sh"]
