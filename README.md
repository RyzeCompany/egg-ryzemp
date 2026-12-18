# RyzeMP · Egg 2.0 para Pterodactyl

[Archivo de importación](egg-ryze-m-p.json) para Linux x86_64, PHP 8.4 ZTS, RyzeRTC y RyzeVanillaGen. Los ajustes de MultiVersion siguen en RyzeMP.

## Migrar un servidor

1. Guarda una copia de mundos, jugadores, plugins, configuraciones y `nethernet/operator-key.pem`. Si usas un PHAR manual, respáldalo también. **Reinstalar reemplaza el PHAR por una release oficial.**
2. En Nests → RyzeMP → Update Egg importa el JSON. Usa Debian para el funcionamiento habitual o la imagen Python 3.12 de la lista para la actualización al arrancar y restauraciones.
3. Revisa Startup. Deja canal `pruebas`, versión `latest` y actualizaciones al iniciar desactivadas para la primera instalación. Reinstala una vez para obtener el lanzador nuevo.
4. Inicia y comprueba `RYZEMP_SERVER_READY`. Esta señal indica que el servidor ejecutó su primer tick. Para aceptar conexiones NetherNet espera también `NetherNet READY`. Publica TCP y UDP en la misma asignación.
5. Si usas un PHAR manual compatible, puedes volver a subirlo con el servidor apagado. Deja desactivada la actualización automática.

El lanzador administra `plugins/RyzeEggRuntime.phar` (API 5) para informar del primer tick, perfilar, preparar dimensiones, pregenerar y filtrar ingresos. Se genera localmente desde el código incluido en el Egg. El proceso normal de juego conserva phar.readonly. Un archivo ajeno que ocupe esa ruta detiene el inicio. Los ajustes de Startup se pasan al proceso sin reescribir tus preferencias. El panel sigue asignando IP y puerto.

## Actualizaciones y recuperación

Todas las variables de la tabla llevan el prefijo `RYZEMP_`.

| Opción | Comportamiento |
|---|---|
| CHANNEL | `pruebas` selecciona prereleases, `estable` releases finales y `desarrollo` solo prereleases de pruebas con segmento dev en la etiqueta. Todos requieren manifiesto verificado. |
| VERSION | `latest` impide bajar automáticamente de versión en el mismo canal. Una etiqueta exacta permite una bajada explícita. Verifica la compatibilidad del mundo antes de usarla. |
| AUTO_UPDATE | `false` por defecto. Con `true` comprueba la release en cada inicio. Sin Python 3.11+ avisa y conserva la instalación. Si el PHAR fue personalizado, omite el reemplazo automático. |
| UPDATE_PHP / UPDATE_RTC / UPDATE_GO | `manual` exige reinstalar cuando cambia el requisito. `auto` permite cambios compatibles y verificados. PHP es manual por defecto. Los otros dos son automáticos. |
| BACKUPS | De 1 a 5 conjuntos de software en `bin/ryzemp/backups/previous`, `previous-2`, etc. Al reducir la cantidad, las copias excedentes se eliminan con la siguiente rotación. |
| RESTORE | Elige 1 para la copia más reciente o 2–5 para otra. Reinicia con Python 3.12. Tras restaurar, pon 0 y reinicia con AUTO_UPDATE=false para rearmar. Solo acepta copias completas. |
| RECOVERY | Con `true`, si un cambio automático no alcanza el primer tick, el siguiente inicio restaura el conjunto anterior y pausa las actualizaciones. Un apagado manual antes del primer tick también cuenta como fallo. Reinicia una vez con AUTO_UPDATE=false para rearmar. |

El respaldo de software excluye mundos, cachés, plugins y bases de datos. La restauración tampoco revierte migraciones de datos. En caso de transacción interrumpida durante la sustitución, usa Reinstalar y conserva el diario. La recuperación por primer tick solo se aplica a actualizaciones automáticas. El lanzador se renueva al importar y reinstalar el Egg.

## Rendimiento

- PROFILE admite `config` (respeta los archivos), `auto`, `low`, `balanced` y `high`. Auto usa el límite de CPU y memoria de cgroups y SERVER_MEMORY. Low usa economy con hasta dos workers, balanced hasta tres y high hasta cuatro. Auto selecciona low con menos de 2 CPU o 3 GiB, high desde 4 CPU y 8 GiB y balanced en los demás casos.
- WORKERS permite 1–32 o auto. MEMORY es el límite principal en MiB. Con un perfil gestionado, auto reserva la mitad de la RAM detectada para el hilo principal. Los workers, la generación y Go consumen memoria adicional.
- PHP_JIT permite activar o desactivar tracing. JIT_BUFFER admite 32, 64, 128 MiB o auto. La prueba de JIT real mantiene la alternativa sin JIT.
- WORLDGEN_PROFILE registra cargas de chunks, chunks nuevos, TPS y carga cada 200 ticks. Mide el rendimiento antes de subir los límites.

## Mundos

- GENERATOR acepta `config`, `normal` o `vanilla`. El valor config respeta el generador del núcleo, que puede ser Vanilla. Para un mundo nuevo Vanilla usa `vanilla`. La opción anterior VANILLA_WORLDGEN=true también prepara los datos. Evita combinarla con normal. En beta.6 el generador solo se usa al crear mundos. Versiones del núcleo con soporte de mundo adicional pueden crear world_vanilla_auto.
- Para Vanilla explícito, el lanzador utiliza VanillaDataFetcher incluido en el PHAR o el comando anterior si existe. Con el descargador actual comprueba `vanilla-worldgen/`, prepara datos en una carpeta temporal y conserva la caché anterior al sustituirla. Si falla, detiene el inicio. CACHE_REPAIR=manual exige intervención para una caché incompleta. Las descargas de Mojang, Temurin y GeyserMC requieren conexión y espacio y están sujetas a sus condiciones. El Egg no redistribuye estos datos.
- ENGINE admite auto, php o go. Go requiere el binario verificado. El núcleo puede recurrir a PHP si el proceso nativo falla. La instalación completa incluye ambos motores.
- SEED es opcional para mundos nuevos. DIMENSIONS=true prepara Nether y End, false desactiva su generación automática, nether o end prepara solo la dimensión indicada del mundo principal. No impide acceder a mundos existentes.
- PREGEN_RADIUS=0 desactiva la pregeneración. De 1 a 64 se recorre un cuadrado de (2r+1)² chunks en cada arranque, de uno en uno y con pausa por debajo de 18 TPS de media. Empieza con 1. Los radios altos elevan el uso de disco y CPU.

## Red

TRANSPORT=auto conserva los archivos. raknet omite la carga de RyzeRTC. both habilita los dos transportes. nethernet admite ingresos NetherNet mediante el filtro de LoginPacket del auxiliar. **RakLib sigue activo** porque RyzeRTC requiere su socket compartido. El ping RakNet puede responder incluso en ese modo. Mantén activo el auxiliar. Esta opción es para conexiones directas, sin pm-proxy.

HTTPS=true usa certificados PEM ya emitidos en `nethernet/fullchain.pem` y `nethernet/privkey.pem`. HTTPS=config respeta los archivos. La renovación del certificado es externa. COMPRESSION admite auto o 0–9. NET_DEBUG muestra el transporte de login y activa debug.level=2.

## Publicar releases compatibles

El instalador verifica el digest de GitHub de `ryzemp-update.json`, el PHAR, los componentes, la ABI, la API nativa y la ejecución de --version. Publica el manifiesto al final y usa una etiqueta nueva para cada versión.

- Los esquemas 1 y 2 antiguos mantienen RyzeVanillaGen v0.1.0 con hash fijado. Para actualizar Go, el esquema 2 puede incluir en vanillagen los campos repo=RyzeCompany/RyzeVanillaGen y tag además de asset=vanillagen-linux-amd64, sha256, protocol=7, algorithm=4 y stage=full.
- El objeto opcional php_runtime admite tag, asset=PHP-8.4-Linux-x86_64-PM5.tar.gz y sha256 del paquete oficial de pmmp/PHP-Binaries. Sin él se conserva PHP durante una actualización automática. La instalación inicial sigue requiriendo el paquete base fijado en el Egg.
- Las incompatibilidades de ABI, protocolo de Go o algoritmo requieren revisar el Egg. No se aceptan enlaces arbitrarios ni artefactos de PR.

## Desarrollo

Edita las fuentes de installer/ y tools/build-egg.py. El JSON incluye tanto el instalador como el lanzador. Para regenerarlo y validarlo ejecuta

```sh
python3 tools/build-egg.py
python3 tools/build-egg.py --check
python3 -m unittest discover -s tests -v
```

[GitHub Actions](.github/workflows/validate-ryzertc-egg.yml) incluye las imágenes del instalador y servidor, la verificación nativa, la recuperación, las pruebas de red y la pregeneración.
