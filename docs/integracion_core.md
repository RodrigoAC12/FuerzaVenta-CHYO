# Integración con Core

## Local

- Backend: `http://localhost:8003`
- Emulador Android: `http://10.0.2.2:8003`
- Teléfono físico: `http://IP_DE_TU_PC:8003`

## Nube

- Backend Render: `https://api-caja-huancayo.onrender.com`

## Comando recomendado local

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8003
```

## Flujo principal

```text
1. Asesor inicia sesión.
2. La app descarga cartera diaria.
3. Asesor abre ficha 360 del cliente.
4. Asesor registra visita.
5. Asesor genera solicitud de crédito.
6. Backend guarda la solicitud en PostgreSQL/Supabase.
7. Portal Core revisa la solicitud.
8. Cliente ve actualización en su app cliente.
```
