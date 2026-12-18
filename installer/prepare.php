<?php
declare(strict_types=1);

use pocketmine\world\generator\vanilla\VanillaDataFetcher;

$archive = new Phar("RyzeMP.phar");
if(isset($archive["src/world/generator/vanilla/VanillaWorldgenSetup.php"])){
    exit(42);
}
require "phar://" . getcwd() . "/RyzeMP.phar/vendor/autoload.php";
if(!class_exists(VanillaDataFetcher::class)){
    throw new RuntimeException("El PHAR no incluye un preparador Vanilla compatible.");
}
$cache = "vanilla-worldgen";
if(is_link($cache)){
    throw new RuntimeException("No se modifica una cache enlazada.");
}
if(VanillaDataFetcher::isReady($cache)){
    echo "[RyzeMP] Cache Vanilla lista.\n";
    exit(0);
}
if(file_exists($cache) && getenv("RYZEMP_CACHE_REPAIR") === "manual"){
    throw new RuntimeException("Cache incompleta. Activa la reparacion automatica.");
}
$tmp = $cache . ".stage-" . bin2hex(random_bytes(6));
$old = $cache . ".previous-" . bin2hex(random_bytes(6));
try{
    VanillaDataFetcher::fetch(getcwd() . "/" . $tmp, static function(string $message) : void{
        echo "[RyzeMP] $message\n";
    });
    if(!VanillaDataFetcher::isReady($tmp)){
        throw new RuntimeException("Datos Vanilla incompletos.");
    }
    if(file_exists($cache) && !rename($cache, $old)){
        throw new RuntimeException("No se pudo respaldar la cache.");
    }
    if(!rename($tmp, $cache)){
        if(is_dir($old)){
            rename($old, $cache);
        }
        throw new RuntimeException("No se pudo activar la cache.");
    }
}finally{
    if(is_dir($tmp)){
        pocketmine\utils\Filesystem::recursiveUnlink($tmp);
    }
}
