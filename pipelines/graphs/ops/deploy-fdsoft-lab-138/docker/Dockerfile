FROM mcr.microsoft.com/dotnet/aspnet:6.0 AS runtime
ARG SERVICE_DIR
ARG ENTRY_DLL
WORKDIR /app

ENV TZ=Asia/Shanghai \
    ASPNETCORE_URLS=http://+:8080 \
    ASPNETCORE_ENVIRONMENT=Production \
    DOTNET_EnableDiagnostics=0

COPY services/${SERVICE_DIR}/ ./

RUN mkdir -p /app/logs /app/DataProtection

EXPOSE 8080
ENV SERVICE_ENTRY_DLL=${ENTRY_DLL}
ENTRYPOINT ["sh", "-c", "exec dotnet \"/app/${SERVICE_ENTRY_DLL}\""]
