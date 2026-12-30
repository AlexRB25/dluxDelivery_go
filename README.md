# Dlux Go

App de usuarios de Dlux para pedir **viajes** (moto, económico, comfort, XL) y **mandar paquetes** (Expo SDK 57 + expo-router). Corre en Android, iPhone y **navegador**.

Funciona solo con la base de Dlux (Supabase). Sin `EXPO_PUBLIC_SUPABASE_URL` y `EXPO_PUBLIC_SUPABASE_PUBLISHABLE_KEY` muestra "La app no está configurada" y no inventa datos. En computadora el mapa ocupa la pantalla con el panel al lado (menú lateral); en celular, pestañas abajo.

## Correr

```bash
npm install
npm run web             # en el navegador
npx expo start          # en el celular con Expo Go
npm run build:web       # genera dist/ (sitio estático; vercel.json ya lo configura)
npm run typecheck
```

## Qué hace

- **Inicio**: mapa, "¿A dónde vas?", viaje o paquete, lugares guardados (`my_addresses`) y recientes, servicios y la sección pequeña "¿Hambre?" que abre Dlux Delivery (solo si existe `EXPO_PUBLIC_DELIVERY_URL`).
- **Origen, destino y hasta 4 paradas**: guardados, recientes o tocar el mapa. El origen es tu ubicación si das permiso; si no, se elige a mano.
- **Elegir servicio**: `quote_trip_options` da servicios, precio, distancia, tiempo y cuánto tarda en llegar el conductor; agendar; tarjeta o efectivo con cambio; códigos de descuento (los revisa la base).
- **Viaje en curso** (`my_trip` cada 4 s): buscando conductor → va por ti → llegó → en camino → llegaste. Agregar parada o cambiar destino (`request_trip_change`), compartir (`share_trip`; quien abre `/compartido?t=…` lo ve con `shared_trip`, sin cuenta), ayuda (911), cancelar (`cancel_trip`).
- **Al terminar**: resumen con lo que dice la base, propina (`add_tip`, solo tarjeta) y calificación (`rate_trip`).
- **Viajes** (`my_trips`): en curso y anteriores, "repetir".
- **Cuenta**: nombre (`update_my_profile`), saldo (`my_balance`), contactos de confianza (en el dispositivo), cerrar sesión.

## Cómo está hecho

- `src/lib/supabase.ts`: cliente de Supabase y `CONFIGURADA`.
- `src/lib/app.tsx`: sesión, borrador del viaje y llamadas a la base; en el dispositivo solo se guardan recientes y contactos.
- `src/lib/real.ts`: traduce lo que responde la base al formato de las pantallas.
- `src/lib/progreso.ts`: título, texto y avance de cada estado del viaje.
- `src/components/Mapa.tsx` / `Mapa.web.tsx`: Leaflet + OpenStreetMap.

## Base (Supabase)

Usa las funciones del bloque «Apps de usuarios» de `admin/supabase/002_plataforma.sql`: `quote_trip_options`, `request_trip`, `my_trips`, `my_trip`, `request_trip_change`, `cancel_trip`, `share_trip`, `shared_trip`, `rate_trip`, `add_tip`, `my_addresses`, `update_my_profile`, `my_balance`.

En Vercel se ponen las variables en el proyecto y se vuelve a publicar. `EXPO_PUBLIC_DELIVERY_URL` apunta a Dlux Delivery.

## Falta

- Buscador de direcciones (Google Places o similar) y rutas por calles.
- Cobro con Stripe (apartar y capturar); hoy la tarjeta solo se registra como método.
- Push de estados, chat/llamada con el conductor, reportes (`open_ticket`) y deep link a Dlux Delivery.
