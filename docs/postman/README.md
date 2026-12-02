# Postman collection

1. Start the API (`docker compose up`).
2. In Postman: **Import**, then choose `library-api.postman_collection.json`.
3. Folder **Endpoints**: one request per endpoint. Send them top to bottom.
4. Folder **Demo: book lifecycle**: right-click, **Run folder**, then **Run**. Each request says what to expect.

`baseUrl` is a collection variable, default `http://localhost:3000/api/v1`. No environment is needed.
