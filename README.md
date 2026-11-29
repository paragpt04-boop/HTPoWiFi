# HTPoWiFi

## Tarjetas y equipos Wi-Fi

El generador crea hasta 500 tarjetas por lote y permite exportarlas a PDF con 50 tarjetas recortables por hoja A4. El PDF muestra el usuario, la clave, la duración y el lugar identificado por el nombre. En **Usuarios**, el botón **Seleccionar** permite marcar tarjetas antiguas, seleccionar todas las visibles tras una búsqueda y eliminarlas con confirmación.

Desde el Dashboard, **Ver equipos Wi-Fi por IP** permite guardar varios puntos de acceso. Para leerlos, activa SNMP v1/v2c de solo lectura en cada equipo y escribe su comunidad de lectura en la app. La pantalla muestra el tráfico de la interfaz elegida y una barra de uso: verde por debajo del 60 %, naranja del 60 al 84 % y roja desde el 85 %. La barra compara el tráfico observado con la velocidad de enlace que declara el equipo. En CPE210 y CPE220, si SNMP no informa la velocidad, usa como referencia el máximo físico documentado de 100 Mb/s para Ethernet y lo indica en pantalla. Ese porcentaje no mide la capacidad real del radio Wi-Fi ni la velocidad negociada del puerto.

Gestor de Hotspot MikroTik para Android. Administra usuarios, sesiones activas y tarjetas prepago del Hotspot de tu RouterOS v7 desde el celular.

## Funciones

- **Dashboard** — Stats del hotspot en tiempo real (usuarios, conectados, expirados)
- **Usuarios** — Crear, editar, eliminar individualmente o por selección, habilitar/deshabilitar, reiniciar tiempo. Expirados separados por perfil.
- **Sesiones activas** — Ver quién está conectado con tráfico, IP, MAC — desconectar individual o masivo
- **Generador de tarjetas** — Crear hasta 500 usuarios por lote, copiar y exportar un PDF de 50 tarjetas por hoja
- **Contabilidad** — Registra el primer uso de cada tarjeta, calcula ingresos a 150 pesos/hora para `default` y 250 pesos/hora para `Premium` (ambos editables), horas y usuarios por día contable desde las 7:00 a. m. Consulta 24, 48 y 72 horas, 7 y 30 días; permite corregir una tarjeta o los totales del día.

## Contabilidad y primer uso

Desde **Contabilidad → Activar**, la aplicación instala el scheduler independiente `htpowifi-first-use` en el router. Cada minuto marca `[ACC:fecha hora]` en el comentario de un usuario cuando este empieza a consumir tiempo. Así se conserva la fecha si el teléfono está apagado. No modifica los perfiles Hotspot ni el lector REST de la aplicación. Antes de activarlo, los usuarios que ya consumieron tiempo reciben `[ACC:?]` y no se cuentan como ingresos nuevos.

Los registros contables se guardan **solo en este teléfono**. Se sincronizan al abrir la aplicación, al volver a ella y cada minuto mientras está abierta. Si un usuario se borra, renueva o reinicia directamente en el router antes de que el teléfono vuelva a sincronizar, su primer uso anterior puede faltar en el historial local. La fecha del router debe estar correcta (NTP). Los cambios de tarifa se aplican a registros nuevos; los anteriores conservan el precio registrado.

## Requisitos

- MikroTik con RouterOS v7 (REST API habilitada por defecto)
- El celular debe tener acceso a la IP del router
- Puerto 80 (HTTP) o 443 (HTTPS) abierto en el router

## Habilitar REST API en RouterOS

La REST API viene habilitada por defecto en RouterOS v7. Verifica que el servicio `www` esté activo:

```
/ip/service print
```

Si `www` está deshabilitado:

```
/ip/service enable www
```

## Compilar

```bash
flutter pub get
flutter build apk --release
```

El APK queda en `build/app/outputs/flutter-apk/app-release.apk`

## Autor

JSUS — [@paragpt04-boop](https://github.com/paragpt04-boop)
