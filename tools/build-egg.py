#!/usr/bin/env python3
"""Generate the self-contained Panel import; no remote scripts run at install time."""
import argparse
import json
import pathlib

root = pathlib.Path(__file__).resolve().parents[1]
path = root / 'egg-ryze-m-p.json'
egg = json.loads(path.read_text())
script = (root / 'installer/install.sh.in').read_text()
def part(name):
    return (root / 'installer' / name).read_text().rstrip()


start = part('start.sh')
for key, file in [('OPTIONS', 'options.sh'), ('BOOT', 'boot.sh'), ('BRIDGE', 'bridge.sh'),
                  ('PREPARE', 'prepare.php'), ('PLUGIN', 'Runtime.php'), ('RUNTIME_UPDATE', 'update.py')]:
    assert start.count(f'@@{key}@@') == 1
    start = start.replace(f'@@{key}@@', part(file))
script = script.replace('@@START@@', start)
assert '@@' not in script
egg['description'] = 'RyzeMP 2.0 | Actualizaciones verificadas, recuperacion, perfiles, Vanilla, Go y RyzeRTC. Linux amd64.'
egg['docker_images']['Python 3.12 - Actualizaciones al iniciar'] = 'ghcr.io/ptero-eggs/yolks:python_3.12'
egg['config']['startup'] = json.dumps({'done': 'RYZEMP_SERVER_READY'})
egg['scripts']['installation']['script'] = script

egg['variables'] = [{
    'name': 'Canal de actualizaciones',
    'description': 'pruebas: ultima prerelease preparada; estable: ultima release estable preparada. desarrollo: prerelease de pruebas con etiqueta dev.',
    'env_variable': 'RYZEMP_CHANNEL', 'default_value': 'pruebas',
    'user_viewable': True, 'user_editable': True,
    'rules': 'required|string|in:pruebas,estable,desarrollo', 'field_type': 'text',
}, {
    'name': 'Generacion Vanilla automatica (beta)',
    'description': 'true: una version compatible crea un mundo Vanilla adicional sin reemplazar el actual; el descargador integrado prepara los datos Java al cargarlo. En beta.6 no causa crash ni genera mundo extra. Requiere red, RAM y espacio.',
    'env_variable': 'RYZEMP_VANILLA_WORLDGEN', 'default_value': 'false',
    'user_viewable': True, 'user_editable': True,
    'rules': 'required|string|in:true,false', 'field_type': 'text',
}, {
    'name': 'Perfil de rendimiento de chunks (beta)',
    'description': 'true: cada 200 ticks muestra chunks cargados, nuevos, TPS y carga del servidor.',
    'env_variable': 'RYZEMP_WORLDGEN_PROFILE', 'default_value': 'false',
    'user_viewable': True, 'user_editable': True,
    'rules': 'required|string|in:true,false', 'field_type': 'text',
}, {
    'name': 'PHP JIT (tracing)',
    'description': 'true (predeterminado): activa PHP 8.4 CLI JIT tracing con buffer configurable. false: desactiva JIT sin reinstalar. Si no se puede iniciar, el lanzador continua sin JIT para evitar caidas.',
    'env_variable': 'RYZEMP_PHP_JIT', 'default_value': 'true',
    'user_viewable': True, 'user_editable': True,
    'rules': 'required|string|in:true,false', 'field_type': 'text',
}]
def option(key, name, default, choices, description):
    rule = 'required|string|in:' + choices if choices else 'required|string|max:160'
    if key == 'SEED':
        rule = 'nullable|string|max:20'
    egg['variables'].append(dict(name=name, description=description, env_variable='RYZEMP_' + key,
        default_value=default, user_viewable=True, user_editable=True, rules=rule, field_type='text'))


boolean = 'true,false'
option('VERSION', 'Version', 'latest', '', 'latest o etiqueta exacta del canal. Una etiqueta permite volver a una version anterior.')
option('AUTO_UPDATE', 'Actualizar al iniciar', 'false', boolean, 'Requiere Python 3.12. Comprueba releases antes del arranque.')
option('UPDATE_PHP', 'Actualizar PHP', 'manual', 'auto,manual', 'auto permite PHP 8.4 oficial si la release declara php_runtime.')
option('UPDATE_RTC', 'Actualizar RyzeRTC', 'auto', 'auto,manual', 'manual bloquea actualizaciones automaticas con cambios de RyzeRTC.')
option('UPDATE_GO', 'Actualizar Go', 'auto', 'auto,manual', 'manual exige reinstalar para cambiar RyzeVanillaGen.')
option('BACKUPS', 'Copias de software', '1', '1,2,3,4,5', 'Cantidad de instalaciones anteriores. Excluye datos de jugadores y mundos.')
option('RECOVERY', 'Recuperacion al arrancar', 'true', boolean, 'Restaura el software previo si una actualizacion automatica no alcanza el primer tick.')
option('RESTORE', 'Restaurar copia una vez', '0', '0,1,2,3,4,5', '0 desactivado. 1 copia mas reciente. Requiere Python. Vuelve a 0 despues.')
option('PROFILE', 'Perfil de rendimiento', 'config', 'config,auto,low,balanced,high', 'config respeta archivos. auto estima el perfil segun CPU y RAM.')
option('JIT_BUFFER', 'Buffer JIT en MiB', '64', 'auto,32,64,128', 'auto ajusta el buffer segun la RAM detectada.')
option('WORKERS', 'Async workers', 'auto', '', 'auto o 1 a 32. Cada hilo de generacion consume RAM.')
option('MEMORY', 'Memoria principal en MiB', 'auto', '', 'auto o desde 256. Reserva RAM para workers y Go.')
option('GENERATOR', 'Generador de mundos nuevos', 'config', 'config,normal,vanilla', 'normal usa PocketMine. vanilla prepara datos. No convierte mundos existentes.')
option('ENGINE', 'Motor de terreno Vanilla', 'auto', 'auto,php,go', 'go exige binario verificado. El nucleo puede usar PHP si falla el motor.')
option('SEED', 'Semilla', '', '', 'Entero para nuevos mundos. Vacio conserva la configuracion.')
option('DIMENSIONS', 'Nether y End', 'config', 'config,true,false,nether,end', 'true prepara ambas. nether o end prepara solo esa dimension. No borra ni bloquea mundos existentes.')
option('PREGEN_RADIUS', 'Pregeneracion del spawn', '0', '', '0 desactiva. Radio 1 a 64 chunks en cuadrado, se recorre al arrancar.')
option('CACHE_REPAIR', 'Reparar cache Vanilla', 'auto', 'auto,manual', 'auto prepara una copia nueva si la cache no esta lista. Requiere Vanilla explicito.')
option('TRANSPORT', 'Transporte de red', 'auto', 'auto,raknet,nethernet,both', 'auto respeta configuracion. raknet omite RyzeRTC. nethernet filtra ingresos y conserva RakLib UDP.')
option('HTTPS', 'HTTPS NetherNet', 'config', 'config,true,false', 'true requiere nethernet/fullchain.pem y nethernet/privkey.pem.')
option('COMPRESSION', 'Compresion de paquetes', 'auto', 'auto,0,1,2,3,4,5,6,7,8,9', 'auto conserva network.compression-level.')
option('NET_DEBUG', 'Diagnostico de red', 'false', boolean, 'Muestra opciones de red y activa debug.level 2. Puede generar muchos logs.')
result = json.dumps(egg, ensure_ascii=False, indent=4) + '\n'
parser = argparse.ArgumentParser()
parser.add_argument('--check', action='store_true')
args = parser.parse_args()
if args.check:
    if result != path.read_text():
        raise SystemExit('Regenerate egg-ryze-m-p.json: python3 tools/build-egg.py')
else:
    path.write_text(result)
