# CLI overrides are ephemeral. Leave existing configuration alone in "config" mode.
fail(){ echo "[RyzeMP] $*" >&2; exit 1; }
number(){
  [[ "$1" =~ ^[1-9][0-9]{0,6}$ ]] && (( $1 >= $2 && $1 <= $3 )) || fail "Valor fuera de rango ($2-$3): $1"
}
args=()
cpu=$(nproc)
ram=${SERVER_MEMORY:-0}
[[ $ram =~ ^[0-9]{1,7}$ ]] || ram=0
ram=$((10#$ram))
cg=/sys/fs/cgroup
if [[ -r $cg/cpu.max ]]; then
  read -r quota period < "$cg/cpu.max"
elif [[ -r $cg/cpu/cpu.cfs_quota_us ]]; then
  quota=$(cat "$cg/cpu/cpu.cfs_quota_us")
  period=$(cat "$cg/cpu/cpu.cfs_period_us")
fi
if [[ ${quota:-} =~ ^[1-9][0-9]*$ && ${period:-} =~ ^[1-9][0-9]*$ ]]; then
  cores=$(( (quota+period-1)/period ))
  (( cores >= cpu )) || cpu=$cores
fi
for file in "$cg/memory.max" "$cg/memory/memory.limit_in_bytes"; do
  [[ -r $file ]] || continue
  bytes=$(cat "$file")
  [[ $bytes =~ ^[0-9]{1,14}$ ]] || continue
  limit=$((bytes/1048576))
  if (( limit > 0 && (ram == 0 || limit < ram) )); then ram=$limit; fi
done
profile=${RYZEMP_PROFILE:-config}
if [[ $profile == auto ]]; then
  profile=balanced
  if (( cpu < 2 || (ram && ram < 3072) )); then profile=low
  elif (( cpu >= 4 && ram >= 8192 )); then profile=high; fi
fi
case $profile in
  config) cap=4 ;;
  low) cap=2; args+=(--performance-profile=economy) ;;
  balanced) cap=3; args+=(--performance-profile=performance) ;;
  high) cap=4; args+=(--performance-profile=performance) ;;
  *) fail 'Perfil invalido' ;;
esac
workers=${RYZEMP_WORKERS:-auto}
if [[ $workers == auto && $profile != config ]]; then
  workers=$((cpu < cap ? cpu : cap))
  if (( ram && workers*1024 > ram )); then workers=$((ram/1024)); fi
  (( workers > 0 )) || workers=1
fi
if [[ $workers != auto ]]; then
  number "$workers" 1 32
  args+=("--settings.async-workers=$workers")
fi
mem=${RYZEMP_MEMORY:-auto}
if [[ $mem == auto && $profile != config ]] && (( ram )); then mem=$((ram/2)); fi
prepare=2048
if [[ $mem != auto ]]; then
  number "$mem" 256 1048576
  (( !ram || mem < ram )) || fail 'Reserva memoria para workers y procesos nativos.'
  args+=("--memory.main-hard-limit=$mem")
  prepare=$mem
fi
if (( ram && prepare > ram*3/4 )); then prepare=$((ram*3/4)); fi
jit=${RYZEMP_JIT_BUFFER:-64}
if [[ $jit == auto ]]; then
  jit=64
  if (( ram && ram < 3072 )); then jit=32
  elif (( ram >= 8192 )); then jit=128; fi
fi
case $jit in 32|64|128) ;; *) fail 'Buffer JIT invalido' ;; esac
transport=${RYZEMP_TRANSPORT:-auto}
case $transport in
  auto) ;;
  raknet) args+=(--enable-raknet=on --enable-nethernet=off) ;;
  nethernet)
    args+=(--enable-raknet=on --enable-nethernet=on)
    echo '[RyzeMP] Solo ingresos NetherNet. RakLib conserva el socket UDP compartido.' ;;
  both) args+=(--enable-raknet=on --enable-nethernet=on) ;;
  *) fail 'Transporte invalido' ;;
esac
case ${RYZEMP_HTTPS:-config} in
  config) ;;
  true)
    [[ $transport != raknet ]] || fail 'HTTPS necesita NetherNet.'
    for pem in nethernet/fullchain.pem nethernet/privkey.pem; do
      [[ -s $pem && -r $pem ]] || fail "Falta $pem"
    done
    args+=(--network.nethernet.https.certificate=nethernet/fullchain.pem --network.nethernet.https.private-key=nethernet/privkey.pem) ;;
  false) args+=(--network.nethernet.https.certificate= --network.nethernet.https.private-key= --network.nethernet.tls.certificate= --network.nethernet.tls.private-key=) ;;
  *) fail 'HTTPS invalido' ;;
esac
case ${RYZEMP_COMPRESSION:-auto} in
  auto) ;;
  [0-9]) args+=("--network.compression-level=$RYZEMP_COMPRESSION") ;;
  *) fail 'Compresion invalida' ;;
esac
if [[ ${RYZEMP_NET_DEBUG:-false} == true ]]; then
  args+=(--debug.level=2)
  echo "[RyzeMP] Red solicitada=$transport TCP/UDP puerto=${SERVER_PORT:-server.properties} HTTPS=${RYZEMP_HTTPS:-config}"
fi
case ${RYZEMP_GENERATOR:-config} in
  config) ;;
  normal) args+=(--level-type=normal) ;;
  vanilla) args+=(--level-type=vanilla); export RYZEMP_VANILLA_WORLDGEN=true ;;
  *) fail 'Generador invalido' ;;
esac
case ${RYZEMP_DIMENSIONS:-config} in
  config) ;;
  true|false) args+=("--dimensions.enabled=$RYZEMP_DIMENSIONS") ;;
  nether|end) args+=(--dimensions.enabled=false) ;;
  *) fail 'Dimensiones invalidas' ;;
esac
if [[ -n ${RYZEMP_SEED:-} ]]; then
  [[ $RYZEMP_SEED =~ ^-?[0-9]{1,19}$ ]] || fail 'Semilla invalida'
  args+=("--level-seed=$RYZEMP_SEED")
fi
radius=${RYZEMP_PREGEN_RADIUS:-0}
[[ $radius == 0 ]] || number "$radius" 1 64
engine=${RYZEMP_ENGINE:-auto}
case $engine in
  auto) ;;
  php) args+=(--chunk-generation.vanilla-native.enabled=false) ;;
  go) args+=(--chunk-generation.vanilla-native.enabled=true --chunk-generation.vanilla-native.binary=bin/ryzemp/vanillagen/vanillagen-linux-amd64) ;;
  *) fail 'Motor invalido' ;;
esac
echo "[RyzeMP] CPU=$cpu RAM=${ram}MiB (0=sin limite detectado) perfil=$profile workers=$workers memoria principal=$mem motor=$engine transporte=$transport"
