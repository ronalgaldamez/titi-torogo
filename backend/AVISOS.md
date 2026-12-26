# Avisos con la app cerrada (Firebase)

Solo Android. Sin configurar Firebase todo funciona igual, pero la app avisa solo mientras está abierta.

## Qué se avisa

| Quién | Cuándo |
| --- | --- |
| Restaurante | Entra un pedido nuevo. Caduca a los 5 minutos, igual que el pedido. También si se cancela uno ya aceptado que no ha salido. |
| Motorista | Hay un pedido listo cerca (misma regla que `CourierAvailability`), se repite si en 2½ minutos nadie lo toma, o el administrador le asigna, le quita o le cancela uno. |
| Cliente | Lleva 5 minutos listo sin motorista (`Order::COURIER_WAIT_SECONDS`), aceptado, en camino, rechazado, cancelado o vencido. No si lo canceló él. |
| Cliente y motorista | Les escriben en el chat del pedido. El aviso no muestra el texto. |

`OrderUpdated::announce` → `App\Support\OrderPush` decide a quién → un trabajo `App\Jobs\SendPush` por teléfono en la cola.
El teléfono (`fid`) se guarda en la fila de su sesión, en `personal_access_tokens`: al cerrarla o revocarla deja de recibir avisos.
Las sesiones vencen a los 7 días (`SANCTUM_EXPIRATION`). Al vencer, restaurante y motorista reciben un último aviso para volver a entrar.
Con la app abierta, Android le entrega el aviso a la app: solo se muestran los que llevan `when_open`, porque los demás ya suenan por WebSocket. Si el WebSocket se cayó, se muestran todos.
Un error de Firebase o de la cola nunca detiene el pedido.

## Los dos archivos de Firebase

Ninguno se sube a Git.

1. **App:** `google-services.json`, de la app Android `com.yerbadigital.torogo`. Va en `frontend/android/app/`.
2. **Servidor:** la llave privada de la cuenta de servicio. Va en `backend/storage/app/firebase.json`, y su ruta completa en `.env`:
   - Local: `FCM_CREDENTIALS=/var/www/html/storage/app/firebase.json`
   - VPS: `FCM_CREDENTIALS=/var/www/torogo/backend/storage/app/firebase.json`, legible solo por el dueño y el grupo del servicio (`chmod 640`).

Después: `php artisan config:cache` en el VPS y reiniciar la cola (`torogo-queue`; en local, el servicio `queue` de Docker).

## Si un aviso no llega

- `php artisan queue:failed` muestra los envíos fallidos.
- «Forzar detención» en los ajustes de Android corta los avisos hasta abrir la app.
- Algunos teléfonos los atrasan para ahorrar batería: quitar a ToroGo de la optimización de batería.
