# 1. szakasz: fordítás a nagy SDK image-ben
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
# Előbb csak a projektfájl, hogy a csomagletöltés gyorsítótárazható legyen
COPY SimpleWebApp.csproj .
RUN dotnet restore
COPY . .
RUN dotnet publish -c Release -o /app --no-restore

# 2. szakasz: futtatás a kis runtime image-ben
FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /app .
ENV ASPNETCORE_HTTP_PORTS=8080
EXPOSE 8080
# Nem rootként fut (biztonság)
USER $APP_UID
ENTRYPOINT ["dotnet", "SimpleWebApp.dll"]
