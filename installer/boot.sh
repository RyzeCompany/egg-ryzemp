updater(){
  python3 -I - --root "$PWD" --php-dir "$PWD/bin/php7" --startup "$PWD/start-ryzemp.sh" \
    --runtime --channel "${RYZEMP_CHANNEL:-pruebas}" "$@" <<'RYZEMP_RUNTIME_UPDATE'
# BEGIN_RYZEMP_UPDATER
@@RUNTIME_UPDATE@@
RYZEMP_RUNTIME_UPDATE
}
state=bin/ryzemp
rollback=${RYZEMP_RESTORE:-0}
case "$rollback" in 0|1|2|3|4|5) ;; *) fail 'Respaldo invalido' ;; esac
if [[ $rollback != 0 ]]; then
  if [[ ! -f $state/restored-$rollback ]]; then
    updater --rollback "$rollback" || fail 'No se pudo recuperar el respaldo. Comprueba Python 3 y la copia.'
    rm -f "$state"/restored-[1-5] "$state/pending.json"
    touch "$state/restored-$rollback" "$state/update-paused"
    echo '[RyzeMP] Copia restaurada. Pon RESTORE=0 y AUTO_UPDATE=false para rearmar.'
    exec bash ./start-ryzemp.sh
  fi
else
  rm -f "$state"/restored-[1-5]
  if [[ ${RYZEMP_AUTO_UPDATE:-false} != true ]]; then
    rm -f "$state/update-paused" "$state/pending.json"
  elif [[ -f $state/pending.json && ${RYZEMP_RECOVERY:-true} == true ]]; then
    updater --rollback 1 || fail 'El arranque anterior no termino y no se pudo restaurar la copia.'
    rm -f "$state/pending.json"
    touch "$state/update-paused"
    echo '[RyzeMP] Arranque incompleto. Software restaurado y actualizaciones pausadas.'
    exec bash ./start-ryzemp.sh
  elif [[ -f $state/update-paused ]]; then
    echo '[RyzeMP] Autoactualizacion pausada. Reinicia con AUTO_UPDATE=false para rearmar.'
  elif ! command -v python3 >/dev/null; then
    echo '[RyzeMP] Actualizacion omitida. Selecciona la imagen Python 3.12 en Startup.' >&2
  elif ! updater; then
    [[ ! -d $state/update-transaction ]] || fail 'Transaccion incompleta. Reinstala.'
    echo '[RyzeMP] Actualizacion fallida. Se conserva la instalacion.' >&2
  fi
fi
