#!/usr/bin/env bash
set -euo pipefail
cd /home/container

if [[ -d bin/ryzemp/update-transaction || -d .ryzemp-update-transaction ]]; then
  echo '[RyzeMP] La actualizacion fue interrumpida. Reinstala para recuperar la instalacion anterior.' >&2
  exit 1
fi

@@OPTIONS@@
@@BOOT@@

if [[ ! -x ./bin/php7/bin/php ]]; then
  echo '[RyzeMP] Falta el PHP de PocketMine. Reinstala este Egg.' >&2
  exit 1
fi
if [[ ! -s ./RyzeMP.phar ]]; then
  echo '[RyzeMP] Falta RyzeMP.phar.' >&2
  echo '[RyzeMP] Reinstala el Egg para descargar automaticamente el PHAR oficial o sube uno existente.' >&2
  exit 1
fi

# Arreglar tambien instalaciones existentes que recibieron el php.ini con una
# extension_dir absoluta del entorno de compilacion (GitHub Actions).
php_ini='./bin/php7/bin/php.ini'
if [[ ! -f "$php_ini" ]]; then
  echo '[RyzeMP] No se encontro el php.ini de PocketMine PHP.' >&2
  exit 1
fi
opcache_file="$(find ./bin/php7 -type f -name opcache.so -print -quit)"
if [[ -z "$opcache_file" ]]; then
  echo '[RyzeMP] No existe opcache.so en la distribucion PHP. Reinstala el Egg.' >&2
  exit 1
fi
ext_dir="$(cd "$(dirname "$opcache_file")" && pwd -P)"
if ! grep -Fxq "extension_dir=\"$ext_dir\"" "$php_ini"; then
  sed -i '/^[[:space:]]*extension_dir[[:space:]]*=/d' "$php_ini"
  printf '\nextension_dir="%s"\n' "$ext_dir" >> "$php_ini"
fi

# El Egg configura Go exclusivamente desde el binario aprobado de su
# release. No heredar valores manuales que apunten a otra version.
unset RYZEMP_VANILLAGEN_BINARY RYZEMP_VANILLAGEN_SHA256 RYZEMP_VANILLAGEN_STAGE RYZEMP_NETHERNET_BINARY
if [[ $engine != php && -L bin/ryzemp/vanillagen/vanillagen-linux-amd64 ]]; then
  fail 'Se rechazo el enlace simbolico de Go.'
fi
if [[ $engine == php ]]; then
  echo '[RyzeMP] Motor PHP seleccionado.'
elif [[ ! -f bin/ryzemp/vanillagen/vanillagen-linux-amd64 ]]; then
  [[ $engine == auto ]] || fail 'Falta RyzeVanillaGen. Reinstala el Egg.'
  args+=(--chunk-generation.vanilla-native.enabled=false)
  echo '[RyzeMP] Go ausente. Se solicita el motor PHP.'
elif [[ -d bin/ryzemp/vanillagen ]]; then
  if [[ -f bin/ryzemp/vanillagen/vanillagen-linux-amd64 && ! -L bin/ryzemp/vanillagen/vanillagen-linux-amd64 &&
        ! -x bin/ryzemp/vanillagen/vanillagen-linux-amd64 && -s bin/ryzemp/vanillagen/SHA256SUMS ]]; then
    # Files/SFTP uploads sometimes drop the executable bit. Verify before chmod.
    if (cd bin/ryzemp/vanillagen && sha256sum -c --status SHA256SUMS); then
      chmod 700 bin/ryzemp/vanillagen/vanillagen-linux-amd64
    fi
  fi
  if [[ -e bin/ryzemp/vanillagen/vanillagen-linux-amd64 ]]; then
    if [[ ! -x bin/ryzemp/vanillagen/vanillagen-linux-amd64 || ! -s bin/ryzemp/vanillagen/SHA256SUMS ]]; then
      echo '[RyzeMP] vanillagen incompleto o sin permisos. Reinstala el Egg.' >&2
      exit 1
    fi
    if ! (cd bin/ryzemp/vanillagen && sha256sum -c --status SHA256SUMS); then
      echo '[RyzeMP] vanillagen no paso la verificacion SHA-256. Reinstala el Egg.' >&2
      exit 1
    fi
    export RYZEMP_VANILLAGEN_BINARY=/home/container/bin/ryzemp/vanillagen/vanillagen-linux-amd64
    export RYZEMP_VANILLAGEN_SHA256="$(sha256sum "$RYZEMP_VANILLAGEN_BINARY" | cut -d ' ' -f1)"
    export RYZEMP_VANILLAGEN_STAGE=full
    echo '[RyzeMP] Go nativo verificado (terrain, materiales y carvers); respaldo PHP disponible.'
  else
    echo '[RyzeMP] Falta el ejecutable RyzeVanillaGen; ejecuta Reinstalar.' >&2
    exit 1
  fi
fi

# Cargar la biblioteca nativa desde su directorio separado del PHAR.
if [[ $transport != raknet ]]; then
if [[ ! -s ./bin/ryzemp/ryzertc/ryzertc.so || ! -s ./bin/ryzemp/ryzertc/lib/libdatachannel.so.0.24 ]]; then
  echo '[RyzeMP] Falta RyzeRTC. Reinstala el Egg para descargar la release oficial.' >&2
  exit 1
fi
export LD_LIBRARY_PATH="/home/container/bin/ryzemp/ryzertc/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

fi
# The Egg loads only the official verified RyzeRTC extension for NetherNet.
# No external pm-nethernet process, no duplicate UDP listener or public port.
# El mismo php.ini sera utilizado por los procesos hijos, incluido ConsoleReader.
export PHPRC=/home/container/bin/php7/bin
mkdir -p ./tmp
export TMPDIR=/home/container/tmp
if [[ $transport == raknet ]]; then
  # Preserve the installed ini for subsequent NetherNet starts.
  [[ ! -L "$TMPDIR/ryze-raknet" && ! -L "$TMPDIR/ryze-raknet/php.ini" ]] || fail 'Ruta PHP invalida.'
  mkdir -p "$TMPDIR/ryze-raknet"
  sed '/^[[:space:]]*extension[[:space:]]*=.*ryzertc/d' "$php_ini" > "$TMPDIR/ryze-raknet/php.ini"
  export PHPRC="$TMPDIR/ryze-raknet"
fi

# Comprobar la carga real de OPCache en el contenedor de ejecucion.
if ! ./bin/php7/bin/php -r 'if(!extension_loaded("Zend OPcache")){fwrite(STDERR, "[RyzeMP] Zend OPcache no se cargo. Comprueba php.ini y opcache.so.\n"); exit(1);}' ; then
  echo '[RyzeMP] PHP no puede cargar OPCache. Revisa bin/php7/bin/php.ini.' >&2
  exit 1
fi

# PHP 8.4 desactiva JIT por defecto. Activarlo solamente en los
# procesos del servidor (CLI), sin alterar php.ini, PHP ni el PHAR.
# Si falla la inicializacion, se usa el interprete PHP normal.
jit_php_args=(-d opcache.enable_cli=1)
case "${RYZEMP_PHP_JIT:-true}" in
  true)
    jit_php_args+=(-d "opcache.jit_buffer_size=${jit}M" -d opcache.jit=tracing)
    if ./bin/php7/bin/php "${jit_php_args[@]}" -r '
      $status = function_exists("opcache_get_status") ? opcache_get_status(false) : false;
      if (!is_array($status) || ($status["jit"]["on"] ?? false) !== true) exit(1);
    ' >/dev/null 2>&1; then
      echo "[RyzeMP] PHP JIT activo (tracing, ${jit}M) para el proceso del servidor."
    else
      echo '[RyzeMP] Aviso: PHP JIT no se pudo inicializar; se continuara sin JIT.' >&2
      jit_php_args=(-d opcache.enable_cli=1 -d opcache.jit_buffer_size=0 -d opcache.jit=disable)
    fi
    ;;
  false)
    jit_php_args+=(-d opcache.jit_buffer_size=0 -d opcache.jit=disable)
    echo '[RyzeMP] PHP JIT desactivado por RYZEMP_PHP_JIT=false.'
    ;;
  *)
    echo '[RyzeMP] RYZEMP_PHP_JIT debe ser true o false.' >&2
    exit 1
    ;;
esac

if [[ $transport != raknet ]]; then
# Verificar carga real del modulo bajo el mismo php.ini y las mismas librerias.
if ! ./bin/php7/bin/php "${jit_php_args[@]}" -r '
  if (!extension_loaded("ryzertc") || !class_exists("RyzeRTC\\Runtime") || RyzeRTC\Runtime::apiVersion() < 2) {
    fwrite(STDERR, "[RyzeMP] No se pudo cargar ryzertc.so. Comprueba php.ini, ABI y librerias.\n");
    exit(1);
  }
  echo "[RyzeMP] RyzeRTC ", RyzeRTC\Runtime::version(), " cargado.\n";
'; then
  echo '[RyzeMP] Arranque detenido: RyzeRTC no esta disponible.' >&2
  exit 1
fi
fi
# The Vanilla data fetcher is already part of RyzeMP: it prepares the
# Java worldgen cache automatically when a Vanilla world is created or loaded.
# Do not execute the removed Vanilla preparation CLI or require its old PHP class.
# New RyzeMP builds consume RYZEMP_VANILLA_WORLDGEN on startup to provision a
# separate, safe Vanilla world; older releases (including beta.6) may not.
case "${RYZEMP_VANILLA_WORLDGEN:-false}" in
  true)
    if ./bin/php7/bin/php "${jit_php_args[@]}" -r '
      try {
        $phar = new Phar("RyzeMP.phar");
        if (!isset($phar["src/Server.php"]) ||
            !str_contains($phar["src/Server.php"]->getContent(), "world_vanilla_auto")) exit(1);
      } catch (Throwable $e) { exit(1); }
    ' >/dev/null 2>&1; then
      echo '[RyzeMP] Vanilla auto habilitado: RyzeMP preparara los datos y creara un mundo nuevo cuando sea necesario. Mundos actuales intactos.'
    else
      echo '[RyzeMP] Aviso: el PHAR instalado es anterior a la creacion automatica de mundos Vanilla del Egg. Se iniciara normalmente; la opcion no creara un mundo adicional hasta publicar una version compatible.' >&2
    fi
    ;;
  false)
    ;;
  *)
    echo '[RyzeMP] RYZEMP_VANILLA_WORLDGEN debe ser true o false.' >&2
    exit 1
    ;;
esac

# Explicit generator selection requires verified data before creating terrain.
if [[ ${RYZEMP_GENERATOR:-config} == vanilla ]]; then
  command -v tar >/dev/null || fail 'Se necesita tar para preparar Vanilla.'
  code=0
  ./bin/php7/bin/php "${jit_php_args[@]}" -d "memory_limit=${prepare}M" -d "sys_temp_dir=$TMPDIR" <<'RYZEMP_PREPARE' || code=$?
@@PREPARE@@
RYZEMP_PREPARE
  if [[ $code != 0 ]]; then
    fail 'Preparacion Vanilla fallida. Arranque cancelado para proteger el mundo.'
  fi
fi
@@BRIDGE@@

echo '[RyzeMP] Red: publica TCP y UDP en la misma asignacion server-port. El Egg no abre el firewall de Wings.'
exec ./bin/php7/bin/php "${jit_php_args[@]}" -d "sys_temp_dir=$TMPDIR" ./RyzeMP.phar --no-wizard --enable-ansi --settings.enable-dev-builds=1 "${args[@]}"
