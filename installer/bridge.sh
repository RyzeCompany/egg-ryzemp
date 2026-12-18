# A real first tick confirms startup even with localized server messages.
mkdir -p plugins
./bin/php7/bin/php -n -d phar.readonly=0 <<'RYZEMP_PLUGIN'
<?php
$target = "plugins/RyzeEggRuntime.phar";
$src = <<<'SOURCE'
@@PLUGIN@@
SOURCE;
$descriptor = "name: RyzeEggRuntime\nmain: ryzemp\\egg\\Runtime\nversion: 2.0.0\napi: 5.0.0\n";
$stub = "<?php /* Managed by RyzeMP Egg */ __HALT_COMPILER(); ?>";
if(is_link($target) || (file_exists($target) && file_get_contents($target, false, null, 0, strlen($stub)) !== $stub)){
    throw new RuntimeException("Ruta reservada ocupada: " . $target);
}
$path = "plugins/.ryze-" . bin2hex(random_bytes(8)) . ".phar";
$phar = new Phar($path);
$phar->startBuffering();
$phar->setStub($stub);
$phar["plugin.yml"] = $descriptor;
$phar["src/ryzemp/egg/Runtime.php"] = $src;
$phar->stopBuffering();
unset($phar);
if(!rename($path, $target)){
    throw new RuntimeException("No se pudo instalar el auxiliar.");
}
RYZEMP_PLUGIN
