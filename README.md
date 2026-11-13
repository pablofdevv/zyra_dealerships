# zyra_dealerships

Sistema de concesionarios para FiveM: ubicaciones con marcadores y blips, stock de vehículos, compra con garaje de destino, prueba de conducción, financiación con cuotas y panel de administración con mapa.

## Funciones verificadas

- Concesionarios definidos desde el panel de administración (comando `/dealer`), con ubicaciones, stock, marcadores y blips (`Config.Markers`).
- Compra de vehículos: se guardan en el garaje indicado (`Config.VehiclePurchase.defaultGarage`), pueden aparecer en el mundo y se dan las llaves (`giveKeysOnPurchase`).
- Prueba de conducción con matrícula `TESTDRIVE` y temporizador de 60 s (`Config.TestDrive`).
- Financiación: cuotas en días, semanas, meses o años (`Config.FinancingConfig`), entrada inicial, interés, cobro automático con `lib.cron` (por defecto cada 10 minutos) y control de pagos atrasados (`maxDelayedPayments`).
- Pago manual de cuotas desde el servidor (`zyra_dealerships:financing:payManualPayment`).
- Generación de matrículas únicas (`custom/server/plate.lua`).
- Mapa Leaflet en la interfaz de administración y tiles en `html/assets/mapStyles/`.
- Textos en inglés (`en`, por defecto) y español (`es`) en `locales/`.

## Tecnologias y dependencias

- Lua (`lua54 'yes'`, `fx_version 'cerulean'`).
- ox_lib: el manifest carga `@ox_lib/init.lua`. El código usa `lib.callback`, `lib.callback.register` y `lib.cron`.
- oxmysql: el servidor carga `@oxmysql/lib/MySQL.lua` y usa tablas de MySQL.
- Framework detectado en `init.lua`: `qbx_core`, `qb-core` o `es_extended`.
- Llaves: el código de `custom/client/keys.lua` dispara `vehiclekeys:client:SetOwner`, el evento de qb-vehiclekeys.
- Interfaz: Bootstrap 5.1.3, Leaflet 1.8.0, Lucide, Coloris, jQuery 3.7.1 y Vue 2, todos desde CDN.
- Requiere `/assetpacks` según `dependency` del manifest.

## Prerrequisitos

- ox_lib.
- oxmysql.
- Qbox, QBCore o ESX.
- Compatible con el recurso de llaves que use tu servidor (ver `custom/client/keys.lua`).
- Recurso `assetpacks` para la dependencia declarada.

## Instalacion

1. Copia la carpeta `zyra_dealerships` en tu directorio `resources`.
2. Importa `database.sql` en la base de datos. Crea `zyra_dealerships` y `zyra_dealerships_financing`. El código también lee este archivo para generar columnas. Pendiente: no he comprobado la migración en un servidor real.
3. Añade a `server.cfg`:

```cfg
ensure oxmysql
ensure ox_lib
ensure assetpacks
ensure zyra_dealerships
```

## Configuracion

- `config/general.lua`: idioma (`Config.Language`, `en`), distancias de carga, comando y permisos, prueba de conducción, compra (`VehiclePurchase`), marcadores (`Markers`), financiación (`FinancingConfig`), cámara y grupos de administrador (`AdminGroups`).
- `init.lua`: detección de framework y comprobación de versión (ver Estado).
- `custom/client/` y `custom/server/`: integración con framework, llaves, notificaciones, financiación y matrículas. Adapta estos archivos a tu servidor.

## Uso

- Comando `/dealer` para abrir el panel de concesionarios.

## Exportaciones

- Cliente: `RayCastGamePlayCamera` y `RotationToDirection` (`client/functions.lua`).

## Estructura

- `client/`: lógica de cliente (concesionario, financiación, creador de ubicaciones, hilos).
- `server/`: lógica de servidor, financiación y clase de base de datos.
- `custom/`: adaptadores de integración.
- `config/general.lua`: configuración.
- `locales/`: textos en `en.json` y `es.json`.
- `html/`: interfaz NUI (`index.html`, `js/`, `css/`, `assets/`).
- `database.sql`: tablas.

## Estado

- Instalación no probada en un servidor FiveM.
- `init.lua` consulta `https://raw.githubusercontent.com/ZyraCompanyES/ScriptsVersions/` para comprobar versiones. Si quieres desactivarlo, revisa esa parte del código.
- `custom/server/financing.lua`: `Custom.canFinanceVehicle` devuelve siempre `success = true`. Es un punto de integración sin implementar.
- Hay una inconsistencia de nombres: `zyra_dealership:routingBucketHandler` (singular) frente a `zyra_dealerships:*`. Pendiente: confirmar si el cliente llama al nombre correcto.
- `html/assets/mapStyles/` ocupa unos 23 MB de tiles de mapa. Revisa si lo necesitas antes de publicar.
- `html/css/main.css.map` es un mapa de origen de la hoja de estilos. Puede eliminarse si no lo necesitas.
- `.vscode/settings.json` contiene solo preferencias del editor.
- `html/index.html` usa `https://r2.fivemanage.com/` como texto de ejemplo en un campo. No es una credencial.

## Licencia

La licencia de este recurso no está definida por el propietario. Hasta que se publique un archivo de licencia, no se conceden derechos de uso, copia o redistribución más allá de lo que el propietario autorice.
