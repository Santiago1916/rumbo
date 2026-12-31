# Conectar un reloj Huawei

Estos pasos son para *development*. Para *production* usa los identificadores de la
[tabla de ambientes](ARCHITECTURE.md#ambientes).

## Cuenta y permisos

1. Crea y verifica una cuenta en [Huawei Developers](https://developer.huawei.com).
2. En AppGallery Connect registra la app iOS `org.rumbo.ios.dev` y solicita
   [Wear Engine](https://developer.huawei.com/consumer/en/doc/connectivity-guides/applying-wearengine-ios-0000001935664117)
   con el permiso *Basic device information* y la dirección de retorno `rumbowearenginedev://wearengine/callback`
   (en *production*, `rumbowearengine://wearengine/callback`). La aprobación tarda de 1 a 2 semanas.

Si un identificador ya está tomado, cámbialo en `ios/Config/*.xcconfig` y `watch/environments/*.json`.

## iPhone

1. Descarga el SDK de Wear Engine para iOS y copia `WearEngineSDK.framework` y `WearEngineSDK.bundle` en `ios/Vendor/`.
2. Copia `ios/Config/Huawei.example.plist` como `ios/Config/Huawei.plist` y complétalo. `watchFingerprint` es
   `org.rumbo.watch.dev_<clave pública en base64>`, del último certificado del `.cer` con que firmas el reloj.
3. Crea `ios/Config/Local.xcconfig` con `DEVELOPMENT_TEAM = <tu equipo de Apple>`.
4. `make ios-project` y ejecuta el esquema **Rumbo Development** en tu iPhone.

Git ignora esos archivos. No los publiques.

## Reloj

1. `make watch-env ENV=development`
2. Abre `watch/` en DevEco Studio y configura la firma con un perfil *Debug* que incluya el UDID del reloj.
3. Compila e instala el paquete. DevEco Assistant, la herramienta oficial, es solo para Android. Desde iPhone existe
   HuaSideload, que no confirma la instalación de apps en el GT 6 Pro.

Antes de subir cambios, vuelve a dejar el reloj en development.
