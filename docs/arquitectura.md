# Arquitectura - Fuerza de Ventas Caja Huancayo

La app pertenece al ecosistema académico Caja Huancayo:

```text
App Fuerza de Ventas Flutter
        ↓ API REST HTTPS/HTTP
Backend Core FastAPI
        ↓
PostgreSQL local / Supabase en nube
```

La app no se conecta directamente a Supabase. Toda operación pasa por el backend FastAPI para mantener una capa de negocio centralizada.

## Módulos

1. Autenticación de asesor.
2. Dashboard operativo.
3. Cartera diaria.
4. Ficha 360 del cliente.
5. Registro de visita.
6. Solicitud de crédito.
7. Pre-evaluación crediticia.
8. Consulta de buró simulada.
9. Reportes.
10. Sincronización básica de pendientes.
