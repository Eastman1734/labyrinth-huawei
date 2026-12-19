// Снимает эталонные данные с ОРИГИНАЛЬНОГО Kotlin-ядра (labyrinth.core). Запуск: tools/make-golden.sh
// Всё, что здесь печатается, TypeScript-порт обязан воспроизвести (точно — для целых и топологии,
// с малым допуском — для вещественных величин, зависящих от libm).
import labyrinth.core.*
import java.io.File
import kotlin.math.*

class J(private val sb: StringBuilder = StringBuilder()) {
    fun raw(s: String): J { sb.append(s); return this }
    fun str(s: String): J { sb.append('"'); for (c in s) when (c) { '"' -> sb.append("\\\""); '\\' -> sb.append("\\\\"); '\n' -> sb.append("\\n"); else -> if (c < ' ') sb.append(String.format("\\u%04x", c.code)) else sb.append(c) }; sb.append('"'); return this }
    fun num(d: Double): J { sb.append(if (d == floor(d) && abs(d) < 1e15) d.toLong().toString() + ".0" else d.toString()); return this }
    fun int(i: Long): J { sb.append(i); return this }
    override fun toString() = sb.toString()
}

fun jd(d: Double) = J().num(d).toString()
fun jl(l: Long) = l.toString()
fun hex64(l: Long) = String.format("%016x", l)
fun jarr(items: List<String>) = "[" + items.joinToString(",") + "]"
fun jobj(vararg kv: Pair<String, String>) = "{" + kv.joinToString(",") { "\"${it.first}\":${it.second}" } + "}"
fun jstr(s: String) = J().str(s).toString()
fun darr(a: DoubleArray) = jarr(a.map { jd(it) })
fun iarr(a: IntArray) = jarr(a.map { it.toString() })
fun bstr(a: BooleanArray) = jstr(a.joinToString("") { if (it) "1" else "0" })

fun fnv(buf: IntArray): Long { var h = 2166136261L; for (v in buf) { for (s in intArrayOf(0, 8, 16, 24)) { h = h xor ((v ushr s) and 0xFF).toLong(); h = (h * 16777619L) and 0xFFFFFFFFL } }; return h }

fun mazeJson(spec: MazeSpec): String {
    val m = MazeGenerator.generate(spec)
    return jobj(
        "rings" to spec.rings.toString(), "seed" to jl(spec.seed), "bias" to jd(spec.tangentialBias), "outer" to jd(spec.outerRadiusPx),
        "ringWidth" to jd(m.ringWidth), "wall" to jd(m.wallThickness), "ball" to jd(spec.ballRadiusPx),
        "sectors" to iarr(m.topology.sectors), "openNext" to bstr(m.openNext), "openIn" to bstr(m.openIn),
        "startCell" to m.startCell.toString(), "solution" to iarr(m.solution), "dist" to iarr(m.distFromCenter),
        "startX" to jd(m.startX), "startY" to jd(m.startY), "outerEdge" to jd(m.outerEdgeRadius), "goalRadius" to jd(m.goalRadius),
        "arcs" to jarr(m.arcs.map { jarr(listOf(it.boundary.toString(), jd(it.radius), jd(it.startAngle), jd(it.sweep))) }),
        "radials" to jarr(m.radials.map { jarr(listOf(it.ring.toString(), jd(it.angle), jd(it.innerRadius), jd(it.outerRadius))) }),
    )
}

class PathFollower(private val maze: Maze, private val cfg: PhysicsConfig) {
    private val pts: List<DoubleArray> = buildWaypoints()
    private var idx = 0
    private fun buildWaypoints(): List<DoubleArray> {
        val w = maze.ringWidth; val t = maze.topology; val sol = maze.solution
        val list = ArrayList<DoubleArray>()
        fun addLine(x1: Double, y1: Double) {
            val last = list.last()
            val n = max(1, ceil(hypot(x1 - last[0], y1 - last[1]) / 4.0).toInt())
            val x0 = last[0]; val y0 = last[1]
            for (k in 1..n) list.add(doubleArrayOf(x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n))
        }
        list.add(doubleArrayOf(maze.cellCenterX(sol[0]), maze.cellCenterY(sol[0])))
        for (i in 0 until sol.size - 1) {
            val a = sol[i]; val b = sol[i + 1]; val ra = t.ringOf(a); val rb = t.ringOf(b)
            if (ra == rb) {
                val rad = (ra + 0.5) * w; val angA = maze.cellCenterAngle(a)
                var d = maze.cellCenterAngle(b) - angA
                while (d > PI) d -= TWO_PI
                while (d < -PI) d += TWO_PI
                val n = max(1, ceil(abs(d) * rad / 4.0).toInt())
                for (k in 1..n) { val ang = angA + d * k / n; list.add(doubleArrayOf(rad * cos(ang), rad * sin(ang))) }
            } else {
                val child = if (rb > ra) b else a; val br = max(ra, rb) * w; val ang = maze.cellCenterAngle(child)
                addLine(br * cos(ang), br * sin(ang)); addLine(maze.cellCenterX(b), maze.cellCenterY(b))
            }
        }
        return list
    }
    fun control(x: Double, y: Double, vx: Double, vy: Double, out: DoubleArray) {
        var best = idx; var bestD = Double.MAX_VALUE
        for (k in idx..min(idx + 10, pts.size - 1)) { val d = hypot(x - pts[k][0], y - pts[k][1]); if (d < bestD) { bestD = d; best = k } }
        idx = best
        val tgt = pts[min(idx + 3, pts.size - 1)]
        val ax = 400.0 * (tgt[0] - x) - 40.0 * vx; val ay = 400.0 * (tgt[1] - y) - 40.0 * vy
        var gx = ax / (cfg.rollFactor * cfg.pxPerMeter * cfg.gravityScale)
        var gy = ay / (cfg.rollFactor * cfg.pxPerMeter * cfg.gravityScale)
        val m = hypot(gx, gy); val maxTilt = STANDARD_GRAVITY * sin(Math.toRadians(30.0))
        if (m > maxTilt) { gx *= maxTilt / m; gy *= maxTilt / m }
        out[0] = gx; out[1] = gy
    }
}

fun gameCfg(def: LevelDef, maze: Maze) = PhysicsConfig(ballRadius = def.spec().ballRadiusPx, pxPerMeter = 2.0 * maze.outerEdgeRadius / 0.09, gravityScale = 1.6)

fun main(args: Array<String>) {
    val dir = File(args[0]); dir.mkdirs()
    fun write(name: String, json: String) { File(dir, name).writeText(json); println("golden/$name: ${json.length} bytes") }

    // ---- RNG ----
    run {
        val seeds = longArrayOf(0, 1, 2, 42, -1, -7, 123456789012345L, 9007199254740991L, 1_000_003L * 7 + 3, 6151L * 17)
        val cases = seeds.map { s ->
            val r = SplitMix64(s)
            val longs = (0 until 24).map { hex64(r.nextLong()) }
            val r2 = SplitMix64(s)
            val ints = listOf(1, 2, 3, 5, 7, 10, 48, 1000, 65537).map { b -> jarr((0 until 4).map { r2.nextInt(b).toString() }) }
            val r3 = SplitMix64(s)
            val doubles = (0 until 12).map { jd(r3.nextDouble()) }
            val r4 = SplitMix64(s)
            val ranged = (0 until 6).map { jd(r4.nextDouble(-3.0, 8.5)) }
            jobj("seed" to jstr(s.toString()), "longs" to jarr(longs.map { jstr(it) }), "ints" to jarr(ints), "doubles" to jarr(doubles), "ranged" to jarr(ranged))
        }
        val lin = listOf(1L to 1, 1L to 2, 123456789L to 5, 1_700_000_000_000L to 9, 4503599627370495L to 3, 9007199254740991L to 11, 0L to 1).map { (rs, n) ->
            val r = SplitMix64(rs * 1_000_003L + n)
            jobj("runSeed" to jstr(rs.toString()), "n" to n.toString(), "longs" to jarr((0 until 4).map { jstr(hex64(r.nextLong())) }))
        }
        write("rng.json", jobj("cases" to jarr(cases), "linear" to jarr(lin)))
    }

    // ---- каталог, отбор, супер-игра, лабиринты ----
    run {
        val levels = LevelCatalog.levels.map { d ->
            jobj("index" to d.index.toString(), "tier" to d.tier.toString(), "number" to d.number.toString(), "rings" to d.rings.toString(),
                "seed" to jl(d.seed), "bias" to jd(d.bias), "label" to jstr(d.label), "difficulty" to jd(d.difficulty), "maze" to mazeJson(d.spec()))
        }
        val select = (0 until LevelCatalog.TIERS).map { t -> jarr(LevelCatalog.selectForTier(t).map { jarr(listOf(jl(it.first), it.second.toString())) }) }
        val supers = listOf(1L, 123456789L, 1_700_000_000_000L, 4503599627370495L).flatMap { rs ->
            (1..4).map { n -> val d = SuperMode.level(rs, n); jobj("runSeed" to jstr(rs.toString()), "n" to n.toString(), "seed" to jl(d.seed), "bias" to jd(d.bias), "rings" to d.rings.toString(), "label" to jstr(d.label), "maze" to mazeJson(d.spec())) }
        }
        val extra = listOf(Triple(1, 1L, 3.0), Triple(2, 99L, 1.5), Triple(3, 5L, 3.5), Triple(12, 7919L, 3.0), Triple(14, 31L, 2.0), Triple(20, 8L, 3.0), Triple(9, -5L, 3.0)).map { (r, s, b) ->
            mazeJson(MazeSpec.proportional(r, s).copy(tangentialBias = b))
        }
        write("levels.json", jobj("levels" to jarr(levels), "selectForTier" to jarr(select), "supers" to jarr(supers), "extra" to jarr(extra),
            "counts" to jobj("tiers" to LevelCatalog.TIERS.toString(), "perTier" to LevelCatalog.PER_TIER.toString(), "count" to LevelCatalog.COUNT.toString(), "firstRings" to LevelCatalog.FIRST_RINGS.toString(), "candidates" to LevelCatalog.CANDIDATES.toString())))
    }

    // ---- физика: сценарии со случайным, но воспроизводимым управлением ----
    run {
        fun scenario(label: String, def: LevelDef, frameDt: Double, seconds: Double, inputSeed: Long, rotate: Boolean, abuse: Boolean, every: Int): String {
            val maze = MazeGenerator.generate(def.spec()); val cfg = gameCfg(def, maze)
            val world = BallWorld(maze, cfg); val rng = SplitMix64(inputSeed)
            var gx = 0.0; var gy = 0.0; var om = 0.0; var al = 0.0; var nextChange = 0.0; var t = 0.0; var frame = 0
            val rows = ArrayList<String>()
            while (t < seconds) {
                if (t >= nextChange) {
                    nextChange = t + rng.nextDouble(0.05, 0.5)
                    val big = abuse && rng.nextDouble() < 0.3
                    val lim = if (big) 30.0 else 5.5
                    gx = rng.nextDouble(-lim, lim); gy = rng.nextDouble(-lim, lim)
                    if (rotate) { om = rng.nextDouble(-8.0, 8.0); al = rng.nextDouble(-40.0, 40.0) } else { om = 0.0; al = 0.0 }
                }
                world.step(frameDt, gx, gy, om, al)
                if (frame % every == 0) rows.add(jarr(listOf(jd(world.x), jd(world.y), jd(world.vx), jd(world.vy), jd(world.lastImpactSpeed), if (world.reachedGoal) "1" else "0")))
                t += frameDt; frame++
            }
            return jobj("label" to jstr(label), "level" to def.index.toString(), "dt" to jd(frameDt), "every" to every.toString(), "inputSeed" to jl(inputSeed), "rotate" to rotate.toString(), "abuse" to abuse.toString(), "rows" to jarr(rows))
        }
        val L = LevelCatalog.levels
        val list = listOf(
            scenario("calm-l1", L[0], 1.0 / 60, 40.0, 11, false, false, 2),
            scenario("calm-l15", L[14], 1.0 / 60, 40.0, 12, false, false, 2),
            scenario("rot-l22", L[21], 1.0 / 60, 30.0, 13, true, false, 2),
            scenario("abuse-l30", L[29], 1.0 / 60, 30.0, 14, true, true, 2),
            scenario("abuse240-l8", L[7], 1.0 / 240, 12.0, 15, true, true, 8),
        )
        // автопилот: время прохождения всех 30 уровней при игровых настройках (тяжесть 1.6, 60 Гц)
        val solve = L.map { def ->
            val maze = MazeGenerator.generate(def.spec()); val cfg = gameCfg(def, maze)
            val world = BallWorld(maze, cfg); val pilot = PathFollower(maze, cfg); val g = DoubleArray(2)
            var t = 0.0; var frames = 0
            while (t < 300.0 && !world.reachedGoal) { pilot.control(world.x, world.y, world.vx, world.vy, g); world.step(1.0 / 60, g[0], g[1]); t += 1.0 / 60; frames++ }
            jobj("level" to def.index.toString(), "frames" to frames.toString(), "reached" to world.reachedGoal.toString(), "x" to jd(world.x), "y" to jd(world.y))
        }
        write("physics.json", jobj("scenarios" to jarr(list), "solve" to jarr(solve)))
    }

    // ---- датчики наклона ----
    run {
        val cases = (0 until 6).map { k ->
            val rng = SplitMix64(100L + k)
            val tilt = TiltInput(if (k % 2 == 0) TiltMode.LIVE else TiltMode.CALM)
            var tNs = 5_000_000_000L + k * 1_000_003L
            val events = ArrayList<String>()
            val outs = ArrayList<String>()
            for (i in 0 until 400) {
                val kind = rng.nextInt(10)
                tNs += when { rng.nextDouble() < 0.02 -> 400_000_000L; else -> 4_000_000L + rng.nextInt(12_000_000) }
                val x = rng.nextDouble(-9.0, 9.0); val y = rng.nextDouble(-9.0, 9.0); val z = rng.nextDouble(-2.0, 10.0)
                val op: String
                var rotVal = 0
                when {
                    kind <= 3 -> { tilt.onAccelerometer(x, y, z, tNs); op = "a" }
                    kind <= 5 -> { tilt.onGravity(x, y, z, tNs); op = "g" }
                    kind <= 8 -> { tilt.onGyroscope(x * 0.2, y * 0.2, z * 0.3, tNs); op = "y" }
                    else -> when (rng.nextInt(5)) {
                        0 -> { tilt.mode = if (tilt.mode == TiltMode.LIVE) TiltMode.CALM else TiltMode.LIVE; op = "m" }
                        1 -> { rotVal = rng.nextInt(4); tilt.setDisplayRotation(rotVal); op = "r" }
                        2 -> { tilt.calibrateZero(); op = "c" }
                        3 -> { tilt.resetZero(); op = "z" }
                        else -> { tilt.onAccelerometer(x, y, z, tNs); op = "a" }
                    }
                }
                // для воспроизведения в TS нужны сами аргументы: сохраняем их точно как были поданы
                events.add(jarr(listOf(jstr(op), jd(x), jd(y), jd(z), jl(tNs), tilt.mode.ordinal.toString(), rotVal.toString())))
                outs.add(jarr(listOf(jd(tilt.gx), jd(tilt.gy), jd(tilt.omegaZ), jd(tilt.alphaZ), jd(tilt.viewGx), jd(tilt.viewGy), jd(tilt.accGx), jd(tilt.accGy),
                    if (tilt.gravitySensorSeen) "1" else "0", jd(tilt.zeroX), jd(tilt.zeroY))))
            }
            jobj("k" to k.toString(), "mode0" to (if (k % 2 == 0) "0" else "1"), "events" to jarr(events), "outs" to jarr(outs))
        }
        write("tilt.json", jobj("cases" to jarr(cases),
            "consts" to jobj("tauLive" to jd(TiltInput.TAU_LIVE), "tauCalm" to jd(TiltInput.TAU_CALM), "maxZero" to jd(TiltInput.MAX_ZERO), "maxGap" to jd(TiltInput.MAX_GAP_S), "maxAlpha" to jd(TiltInput.MAX_ALPHA))))
    }

    // ---- параллакс, покой, ворота активности, вибро, энергия ----
    run {
        val rng = SplitMix64(7)
        val par = Parallax(); val rowsP = ArrayList<String>()
        for (i in 0 until 300) {
            val dt = rng.nextDouble(0.004, 0.05); val tx = if (i < 150) rng.nextDouble(-8.0, 8.0) else 0.0; val ty = if (i < 150) rng.nextDouble(-8.0, 8.0) else 0.0
            par.update(dt, tx, ty)
            rowsP.add(jarr(listOf(jd(dt), jd(tx), jd(ty), jd(par.sx), jd(par.sy), jd(par.shiftX(18.0, 1.3)), jd(par.shiftY(18.0, 1.3)), par.isSettled(tx, ty).toString())))
        }
        val st = StillnessDetector(); val rowsS = ArrayList<String>()
        for (i in 0 until 300) {
            val dt = 1.0 / 60; val jitter = if ((i / 70) % 2 == 0) 0.02 else 0.6
            val gx = rng.nextDouble(-jitter, jitter); val gy = rng.nextDouble(-jitter, jitter)
            rowsS.add(jarr(listOf(jd(gx), jd(gy), st.update(dt, gx, gy).toString())))
        }
        val gate = ActivityGate(); val rowsG = ArrayList<String>()
        for (i in 0 until 400) {
            val moving = i < 100 || i in 220..250
            val speed = if (moving) 50.0 else 0.0; val settled = !moving; val omega = if (i in 230..240) 1.0 else 0.0
            val gx = if (moving) rng.nextDouble(-1.0, 1.0) else 0.5; val gy = 0.25
            val idleRes = gate.onFrame(1.0 / 60, speed, settled, omega, gx, gy, 0.5, 0.25)
            val doWake = gate.idle && i % 20 == 0; val wakeAx = 0.5 + (i % 40) * 0.01
            val wake = if (doWake) gate.shouldWake(0.0, wakeAx, 0.25) else false
            rowsG.add(jarr(listOf(jd(speed), settled.toString(), jd(omega), jd(gx), jd(gy), doWake.toString(), jd(wakeAx), idleRes.toString(), gate.idle.toString(), wake.toString())))
        }
        val hp = HapticPolicy(); val rowsH = ArrayList<String>()
        var now = 1000L
        for (i in 0 until 200) { now += rng.nextInt(90); val v = rng.nextDouble(0.0, 2600.0); if (i == 100) { hp.strength = 5; hp.thresholdPxS = 300.0 }; rowsH.add(jarr(listOf(jl(now), jd(v), hp.onImpact(now, v).toString()))) }
        val maze = LevelCatalog.levels.map { d -> val m = MazeGenerator.generate(d.spec()); jarr(listOf(jd(DisplayPower.wallArea(m)), jd(DisplayPower.mazeIndex(m, DifficultyPalette.wallTop(d.difficulty))))) }
        val px = listOf(0xFF000000.toInt(), 0xFFFFFFFF.toInt(), 0xFFFF0000.toInt(), 0xFF00FF00.toInt(), 0xFF0000FF.toInt(), 0xFF0E141A.toInt(), 0xFF7A1A33.toInt()).map { jarr(listOf(it.toLong().and(0xFFFFFFFFL).toString(), jd(DisplayPower.pixelCost(it)))) }
        write("misc.json", jobj("parallax" to jarr(rowsP), "stillness" to jarr(rowsS), "gate" to jarr(rowsG), "haptic" to jarr(rowsH), "powerMazes" to jarr(maze), "pixelCost" to jarr(px)))
    }

    // ---- палитра ----
    run {
        val ds = (0..40).map { it / 40.0 } + listOf(-0.5, 1.7)
        val rows = ds.map { d -> jarr(listOf(jd(d), jd(DifficultyPalette.hue(d)), DifficultyPalette.wallTop(d).toLong().and(0xFFFFFFFFL).toString(), DifficultyPalette.wallBase(d).toLong().and(0xFFFFFFFFL).toString(), DifficultyPalette.accent(d).toLong().and(0xFFFFFFFFL).toString())) }
        val rng = SplitMix64(3)
        val lerps = (0 until 200).map { val a = rng.nextLong().toInt(); val b = rng.nextLong().toInt(); val f = rng.nextDouble(-0.2, 1.2); jarr(listOf((a.toLong() and 0xFFFFFFFFL).toString(), (b.toLong() and 0xFFFFFFFFL).toString(), jd(f), (DifficultyPalette.lerp(a, b, f).toLong() and 0xFFFFFFFFL).toString(), (DifficultyPalette.dim(a, f).toLong() and 0xFFFFFFFFL).toString(), jd(DifficultyPalette.redness(a)))) }
        val hsvs = (0 until 200).map { val h = rng.nextDouble(-400.0, 800.0); val s = rng.nextDouble(); val v = rng.nextDouble(); jarr(listOf(jd(h), jd(s), jd(v), (DifficultyPalette.hsv(h, s, v).toLong() and 0xFFFFFFFFL).toString())) }
        write("palette.json", jobj("difficulty" to jarr(rows), "lerp" to jarr(lerps), "hsv" to jarr(hsvs)))
    }

    // ---- прогресс и строки ----
    run {
        val times = listOf(1, 49, 50, 99, 100, 949, 950, 1000, 12345, 59949, 59950, 60000, 75049, 600000, 3599999).flatMap { ms -> listOf("с", "s", "秒", "초", "sec").map { u -> jarr(listOf(ms.toString(), jstr(u), jstr(Progress.formatTime(ms, u)))) } }
        val parses = listOf("", "  ", "0:100", "3:4500,1:2500", "1:2500,1:100", "x", "5:abc,6:7", "-1:5,30:5,29:5,2:0,2:-4", "4:2147483647,5:2147483648", "1:2:3,7:900", " 7 : 900 ,8:1", "+3:+5", "12:34,12:35,", ",,,", "a:b:c")
        val parseRows = parses.map { s -> val p = Progress.parse(s); jarr(listOf(jstr(s), jstr(p.serialize()), p.completedCount().toString(), p.nextUnfinished().toString())) }
        val strings = S.values().map { k -> jarr(Lang.values().map { l -> jstr(Strings.TABLE.getValue(k)[l.ordinal]) }) }
        val subs = listOf(S.PLAY_FROM, S.PLAY_LEVEL, S.TIER).flatMap { k -> Lang.values().map { l -> jarr(listOf(jstr(I18n(l).t(k, 7)), jstr(I18n(l).t(k, "ab", 3)))) } }
        val times2 = Lang.values().map { l -> jstr(I18n(l).time(12345)) }
        val codes = listOf("ru", "RU", "ru-RU", "zh-Hans-CN", "ko", "ja_JP", "xx", "", "e", "pt-BR", "ES", "it").map { c -> jarr(listOf(jstr(c), Lang.fromCode(c).ordinal.toString())) } + listOf(jarr(listOf("null", Lang.fromCode(null).ordinal.toString())))
        write("text.json", jobj("formatTime" to jarr(times), "parse" to jarr(parseRows), "strings" to jarr(strings), "substitute" to jarr(subs), "time" to jarr(times2), "codes" to jarr(codes),
            "authors" to jstr(Strings.AUTHORS), "keys" to jarr(S.values().map { jstr(it.name) }), "langs" to jarr(Lang.values().map { jarr(listOf(jstr(it.name), jstr(it.code), jstr(it.nativeName))) })))
    }

    // ---- текст на круглом экране ----
    run {
        val rows = ArrayList<String>()
        for (R in listOf(233.0, 240.0)) for (dy in listOf(-190.0, -120.0, -40.0, 0.0, 14.0, 90.0, 170.0, 200.0)) for (len in listOf(3, 9, 18, 40)) for (extra in listOf(0.0, 74.0)) {
            val f = RoundText.fit(R, dy, 40.0, 22.0, 14.0, extra) { s -> 0.52 * s * len }
            rows.add(jarr(listOf(jd(R), jd(dy), len.toString(), jd(extra), jd(f.size), f.fits.toString(), jd(f.width), jd(f.allowed))))
        }
        val layout = MenuLayout.Kind.values().flatMap { k -> listOf(false, true).map { sub -> jarr(listOf(k.ordinal.toString(), sub.toString(), jd(MenuLayout.rowHeight(k, sub)), jarr(MenuLayout.lines(k, sub).map { jarr(listOf(it.role.ordinal.toString(), jd(it.baselineOffset), jd(it.maxSize), jd(it.minSize))) }))) } }
        write("roundtext.json", jobj("fit" to jarr(rows), "layout" to jarr(layout)))
    }

    // ---- мультик ----
    run {
        val buf = IntArray(Cutscene.W * Cutscene.H)
        val hashes = (0..400).map { i -> val t = i * 0.05; Cutscene.render(t, buf); jarr(listOf(jd(t), jl(fnv(buf)))) }
        val extraT = listOf(-3.0, 0.0, 0.31, 0.79999, 0.8, 2.999, 3.0001, 17.0, 17.1999, 17.2, 17.9, 19.999, 20.0, 99.0)
        val extra = extraT.map { t -> Cutscene.render(t, buf); jarr(listOf(jd(t), jl(fnv(buf)))) }
        val dumpT = listOf(0.4, 1.7, 5.3, 9.7, 14.2, 17.6, 19.9)
        val frames = dumpT.map { t -> Cutscene.render(t, buf); jobj("t" to jd(t), "px" to jarr(buf.map { (it.toLong() and 0xFFFFFFFFL).toString() })) }
        val cams = (0..80).map { jarr(listOf(jd(it * 0.25), jd(Cutscene.cameraX(it * 0.25)), jd(Cutscene.heroScreenX(it * 0.25)))) }
        write("cutscene.json", jobj("hashes" to jarr(hashes), "extra" to jarr(extra), "frames" to jarr(frames), "camera" to jarr(cams)))
    }

    // ---- синтезатор ----
    run {
        val menu = ChiptuneSynth.render(ChiptuneSynth.Songs.MENU); val vic = ChiptuneSynth.render(ChiptuneSynth.Songs.VICTORY)
        fun h(a: ShortArray): Long { var x = 2166136261L; for (s in a) { val v = s.toInt(); x = x xor (v and 0xFF).toLong(); x = (x * 16777619L) and 0xFFFFFFFFL; x = x xor ((v shr 8) and 0xFF).toLong(); x = (x * 16777619L) and 0xFFFFFFFFL }; return x }
        val hz = (0..127).map { jd(ChiptuneSynth.midiToHz(it)) }
        File(dir, "menu_theme.kt.wav").writeBytes(ChiptuneSynth.toWav(menu))
        File(dir, "victory_theme.kt.wav").writeBytes(ChiptuneSynth.toWav(vic))
        write("chiptune.json", jobj("menuSamples" to menu.size.toString(), "victorySamples" to vic.size.toString(), "menuHash" to jl(h(menu)), "victoryHash" to jl(h(vic)),
            "menuDuration" to jd(ChiptuneSynth.Songs.MENU.durationS), "victoryDuration" to jd(ChiptuneSynth.Songs.VICTORY.durationS), "hz" to jarr(hz),
            "chords" to jarr(ChiptuneSynth.Songs.MENU.chords.map { jarr(listOf(jstr(it.name), it.bass.toString(), iarr(it.arp), jarr(it.pitchClasses.sorted().map { p -> p.toString() }))) })))
    }
}
