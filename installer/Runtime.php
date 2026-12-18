<?php
declare(strict_types=1);

namespace ryzemp\egg;

use pocketmine\world\dimension\Dimension;
use pocketmine\event\Listener;
use pocketmine\event\EventPriority;
use pocketmine\event\server\DataPacketReceiveEvent;
use pocketmine\network\mcpe\protocol\LoginPacket;
use pocketmine\event\world\ChunkLoadEvent;
use pocketmine\plugin\PluginBase;
use pocketmine\scheduler\ClosureTask;

final class Runtime extends PluginBase implements Listener{
    private int $loads = 0;
    private int $created = 0;

    public function onChunkLoad(ChunkLoadEvent $event) : void{
        ++$this->loads;
        if($event->isNewChunk()){
            ++$this->created;
        }
    }

    protected function onEnable() : void{
        $netherOnly = getenv("RYZEMP_TRANSPORT") === "nethernet";
        $debug = getenv("RYZEMP_NET_DEBUG") === "true";
        if($netherOnly || $debug){
            // RyzeRTC requires RakLib to keep ownership of the shared UDP socket.
            $this->getServer()->getPluginManager()->registerEvent(DataPacketReceiveEvent::class,
                function(DataPacketReceiveEvent $event) use ($netherOnly, $debug) : void{
                    if(!$event->getPacket() instanceof LoginPacket){
                        return;
                    }
                    $session = $event->getOrigin();
                    $transport = $session->getTransportName();
                    if($debug){
                        $this->getLogger()->info("Login transport=" . $transport);
                    }
                    if($netherOnly && $transport !== "nethernet"){
                        $event->cancel();
                        $session->disconnect("This server requires NetherNet.");
                    }
                }, EventPriority::LOWEST, $this);
        }
        if(getenv("RYZEMP_WORLDGEN_PROFILE") === "true"){
            $this->getServer()->getPluginManager()->registerEvents($this, $this);
            $this->getScheduler()->scheduleDelayedRepeatingTask(new ClosureTask(function() : void{
                $server = $this->getServer();
                $this->getLogger()->info(sprintf(
                    "[Worldgen perf] 200 ticks | chunks=%d nuevos=%d TPS=%.2f carga=%.1f%%",
                    $this->loads, $this->created, $server->getTicksPerSecondAverage(), $server->getTickUsageAverage()
                ));
                $this->loads = $this->created = 0;
            }), 200, 200);
        }
        $this->getScheduler()->scheduleDelayedTask(new ClosureTask(function() : void{
            $server = $this->getServer();
            $world = $server->getWorldManager()->getDefaultWorld();
            if($world === null || !$server->isRunning()){
                return;
            }
            $selected = getenv("RYZEMP_DIMENSIONS");
            if($selected === "nether" || $selected === "end"){
                $manager = $server->getWorldManager();
                $enabled = $manager->areDimensionsEnabled();
                try{
                    $manager->setDimensionsEnabled(true);
                    $linked = $manager->getLinkedWorld($world, $selected === "nether" ? Dimension::NETHER : Dimension::END);
                    if($linked === null){
                        $this->getLogger()->error("No se pudo preparar la dimension " . $selected);
                        $server->shutdown();
                        return;
                    }
                }finally{
                    $manager->setDimensionsEnabled($enabled);
                }
            }
            $pending = $server->getDataPath() . "bin/ryzemp/pending.json";
            if(is_file($pending)){
                unlink($pending);
            }
            $this->getLogger()->info("RYZEMP_SERVER_READY");
            $radius = (int) getenv("RYZEMP_PREGEN_RADIUS");
            if($radius < 1 || $radius > 64){
                return;
            }
            $spawn = $world->getSpawnLocation();
            $x = $spawn->getFloorX() >> 4;
            $z = $spawn->getFloorZ() >> 4;
            $width = $radius * 2 + 1;
            $total = $width ** 2;
            $index = 0;
            $waiting = false;
            $failed = false;
            $this->getLogger()->info("Pregenerando $total chunks del mundo principal.");
            $task = new ClosureTask(function() use (&$task, $world, $x, $z, $radius, $width, $total, &$index, &$waiting, &$failed) : void{
                if($failed || !$world->isLoaded() || $index >= $total && !$waiting){
                    $task->getHandler()?->cancel();
                    $this->getLogger()->info($failed || !$world->isLoaded() ? "Pregeneracion interrumpida." : "Pregeneracion completa ($total chunks).");
                    return;
                }
                if($waiting || $this->getServer()->getTicksPerSecondAverage() < 18){
                    return;
                }
                $cx = $x - $radius + $index % $width;
                $cz = $z - $radius + intdiv($index, $width);
                ++$index;
                $waiting = true;
                $world->requestChunkPopulation($cx, $cz, null)->onCompletion(
                    static function() use (&$waiting) : void{ $waiting = false; },
                    static function() use (&$failed) : void{ $failed = true; }
                );
            });
            $this->getScheduler()->scheduleRepeatingTask($task, 2);
        }), 1);
    }
}
