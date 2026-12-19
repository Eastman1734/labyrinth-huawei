import { ArcWall, Maze, RadialWall } from './Maze';
import { STANDARD_GRAVITY, TWO_PI, hypot } from './MathUtil';

/**
 * Параметры физики (порт PhysicsConfig). Единицы: пиксели и секунды; ускорения на входе — в м/с² (как отдаёт датчик).
 * pxPerMeter задаёт «воображаемый физический размер» лабиринта (по умолчанию 90 мм): главная ручка скорости игры.
 */
export class PhysicsConfig {
  ballRadius: number;
  pxPerMeter: number;
  /** Сплошной шар, катящийся без проскальзывания: a = 5/7·g_∥. 1.0 — скользящая шайба. */
  rollFactor: number = 5.0 / 7.0;
  /** Коэффициент восстановления при ударе о стенку. */
  restitution: number = 0.35;
  /** Базовый порог (px/с): ниже него нормальная скорость сближения со стенкой — не удар, отскока нет. */
  restitutionThreshold: number = 40.0;
  /** Кулоновское трение о стенку. */
  wallFriction: number = 0.05;
  /** «Тяжесть»: множитель g (и сопротивления качению). */
  gravityScale: number = 1.0;
  /** Сопротивление качению (безразмерный коэффициент, замедление = μ·g·rollFactor). */
  rollingResistance: number = 0.012;
  /** Линейное затухание, 1/с. */
  linearDrag: number = 0.2;
  maxSpeed: number = 3000.0;
  /** Ограничение входного ускорения (м/с²): защита от выбросов датчика. */
  maxInputAccel: number = 40.0;
  /** Множитель псевдосил вращающейся системы. */
  gyroGain: number = 1.0;
  /** Максимальное перемещение за подшаг, доля от (радиус шарика + полутолщина стенки). */
  maxSubstepFraction: number = 0.4;
  /** Максимальная длина подшага, с. */
  maxSubstepSeconds: number = 1.0 / 240;

  constructor(ballRadius: number, pxPerMeter: number) {
    this.ballRadius = ballRadius;
    this.pxPerMeter = pxPerMeter;
  }

  clone(): PhysicsConfig {
    const c = new PhysicsConfig(this.ballRadius, this.pxPerMeter);
    c.rollFactor = this.rollFactor;
    c.restitution = this.restitution;
    c.restitutionThreshold = this.restitutionThreshold;
    c.wallFriction = this.wallFriction;
    c.gravityScale = this.gravityScale;
    c.rollingResistance = this.rollingResistance;
    c.linearDrag = this.linearDrag;
    c.maxSpeed = this.maxSpeed;
    c.maxInputAccel = this.maxInputAccel;
    c.gyroGain = this.gyroGain;
    c.maxSubstepFraction = this.maxSubstepFraction;
    c.maxSubstepSeconds = this.maxSubstepSeconds;
    return c;
  }

  /** Настройки «ощущения» из меню (Kotlin: cfg.copy(gravityScale=…, wallFriction=…, restitution=…, rollingResistance=…)). */
  withFeel(gravityScale: number, wallFriction: number, restitution: number, rollingResistance: number): PhysicsConfig {
    const c = this.clone();
    c.gravityScale = gravityScale;
    c.wallFriction = wallFriction;
    c.restitution = restitution;
    c.rollingResistance = rollingResistance;
    return c;
  }

  /** Привязка к лабиринту (Kotlin: cfg.copy(ballRadius=…, pxPerMeter=…)). */
  withMaze(ballRadius: number, pxPerMeter: number): PhysicsConfig {
    const c = this.clone();
    c.ballRadius = ballRadius;
    c.pxPerMeter = pxPerMeter;
    return c;
  }

  static forMaze(maze: Maze, ballRadius: number, physicalDiameterM: number = 0.09): PhysicsConfig {
    return new PhysicsConfig(ballRadius, 2 * maze.outerEdgeRadius / physicalDiameterM);
  }
}

const MAX_PASSES: number = 6;

/**
 * Шарик в лабиринте (порт BallWorld). Система координат ядра: x вправо, y вверх, начало в центре.
 * Вход step: (gx, gy) — внутриплоскостная составляющая «эффективной гравитации» g − a_устройства в м/с²,
 * omegaZ/alphaZ — угловая скорость (рад/с) и ускорение вокруг нормали к экрану, против часовой — положительно.
 * Модель: полунеявный Эйлер с адаптивным разбиением шага, точные столкновения с дугами и отрезками.
 */
export class BallWorld {
  readonly maze: Maze;
  config: PhysicsConfig;
  private px: number;
  private py: number;
  private pvx: number = 0.0;
  private pvy: number = 0.0;
  private impact: number = 0.0;
  private goal: boolean = false;
  /** Вызывается после каждого подшага (для тестов-инвариантов). В игре не задавать. */
  substepListener: (() => void) | undefined = undefined;
  /** Радиус касания шарика со стенкой по осевой линии: радиус шарика + полутолщина стенки. */
  readonly contactRadius: number;
  private restBase: number = 0.0;
  private restCurv: number = 0.0;

  constructor(maze: Maze, config: PhysicsConfig) {
    this.maze = maze;
    this.config = config;
    this.px = maze.startX;
    this.py = maze.startY;
    this.contactRadius = config.ballRadius + maze.wallThickness / 2;
    if (!(this.contactRadius < maze.ringWidth)) {
      throw new Error('Шарик не помещается в кольцо');
    }
  }

  get x(): number {
    return this.px;
  }

  get y(): number {
    return this.py;
  }

  get vx(): number {
    return this.pvx;
  }

  get vy(): number {
    return this.pvy;
  }

  /** Максимальная нормальная скорость настоящего удара о стенку за последний step, px/с (для вибро); прижатие не считается. */
  get lastImpactSpeed(): number {
    return this.impact;
  }

  /** Шарик в лунке (центр ближе goalRadius к центру) после последнего step. */
  get reachedGoal(): boolean {
    return this.goal;
  }

  /** Поставить шарик на старт лабиринта и обнулить скорость. */
  reset(): void {
    this.resetTo(this.maze.startX, this.maze.startY, 0.0, 0.0);
  }

  /** Поставить шарик в точку (x, y) с заданной скоростью (в основном для тестов). */
  resetTo(x: number, y: number, vx: number, vy: number): void {
    this.px = x;
    this.py = y;
    this.pvx = vx;
    this.pvy = vy;
    this.impact = 0.0;
    this.goal = false;
  }

  step(dt: number, gx: number, gy: number, omegaZ: number = 0.0, alphaZ: number = 0.0): void {
    if (!(dt > 0.0)) {
      throw new Error('dt must be positive');
    }
    const c = this.config;
    let ix = gx;
    let iy = gy;
    const mag = hypot(ix, iy);
    if (mag > c.maxInputAccel) {
      const f = c.maxInputAccel / mag;
      ix *= f;
      iy *= f;
    }

    const gs = c.gravityScale;
    const ax0 = c.rollFactor * ix * c.pxPerMeter * gs;
    const ay0 = c.rollFactor * iy * c.pxPerMeter * gs;
    const rrDecel = c.rollingResistance * STANDARD_GRAVITY * c.pxPerMeter * c.rollFactor * gs;
    const gyro = c.rollFactor * c.gyroGain;
    const rotating = omegaZ !== 0.0 || alphaZ !== 0.0;
    const maxStep = c.maxSubstepFraction * this.contactRadius;

    this.impact = 0.0;
    let remaining = dt;
    while (remaining > 1e-12) {
      const speed = hypot(this.pvx, this.pvy);
      let h = Math.min(remaining, c.maxSubstepSeconds);
      if (speed * h > maxStep) {
        h = maxStep / speed;
      }

      let ax = ax0;
      let ay = ay0;
      if (rotating) {
        // Псевдосилы во вращающейся системе: a = −2Ω×v − Ω×(Ω×r) − dΩ/dt×r при Ω = ω·ẑ
        ax += gyro * (2 * omegaZ * this.pvy + omegaZ * omegaZ * this.px + alphaZ * this.py);
        ay += gyro * (-2 * omegaZ * this.pvx + omegaZ * omegaZ * this.py - alphaZ * this.px);
      }
      // динамический порог удара: сколько нормальной скорости шарик «набирает» за подшаг и без всякого удара
      this.restBase = c.restitutionThreshold + 2.0 * h * hypot(ax, ay);
      this.restCurv = 2.0 * h * speed * speed;

      this.pvx += ax * h;
      this.pvy += ay * h;

      // Сопротивление качению (кулоновское): «шарик стоит при малом наклоне»
      let sp = hypot(this.pvx, this.pvy);
      if (sp > 0.0) {
        const dv = rrDecel * h;
        if (dv >= sp) {
          this.pvx = 0.0;
          this.pvy = 0.0;
        } else {
          const f = (sp - dv) / sp;
          this.pvx *= f;
          this.pvy *= f;
        }
      }
      const drag = Math.exp(-c.linearDrag * h);
      this.pvx *= drag;
      this.pvy *= drag;
      sp = hypot(this.pvx, this.pvy);
      if (sp > c.maxSpeed) {
        const f = c.maxSpeed / sp;
        this.pvx *= f;
        this.pvy *= f;
      }

      this.px += this.pvx * h;
      this.py += this.pvy * h;
      this.resolveContacts();
      const listener = this.substepListener;
      if (listener !== undefined) {
        listener();
      }
      remaining -= h;
    }
    this.goal = this.maze.goalRadius > 0.0 && hypot(this.px, this.py) < this.maze.goalRadius;
  }

  // ---- столкновения ----------------------------------------------------------------------

  private resolveContacts(): void {
    const maze = this.maze;
    const w = maze.ringWidth;
    for (let pass = 0; pass < MAX_PASSES; pass++) {
      let touched = false;
      const rho = hypot(this.px, this.py);
      const i0 = Math.min(Math.trunc(rho / w), maze.ringCount);
      let cosPhi: number;
      let sinPhi: number;
      if (rho > 1e-9) {
        cosPhi = this.px / rho;
        sinPhi = this.py / rho;
      } else {
        cosPhi = 1.0;
        sinPhi = 0.0;
      }
      let phi = Math.atan2(this.py, this.px);
      if (phi < 0) {
        phi += TWO_PI;
      }

      const kMax = Math.min(i0 + 1, maze.ringCount + 1);
      for (let k = i0; k <= kMax; k++) {
        const arcs = maze.arcsByBoundary[k];
        for (let q = 0; q < arcs.length; q++) {
          if (this.contactArc(arcs[q], phi, cosPhi, sinPhi)) {
            touched = true;
          }
        }
      }
      const rMax = Math.min(maze.ringCount, i0 + 1);
      for (let r = Math.max(0, i0 - 1); r <= rMax; r++) {
        const rws = maze.radialsByRing[r];
        for (let q = 0; q < rws.length; q++) {
          if (this.contactSegment(rws[q])) {
            touched = true;
          }
        }
      }
      if (!touched) {
        break;
      }
    }
  }

  private contactArc(a: ArcWall, phi: number, cosPhi: number, sinPhi: number): boolean {
    let inSpan = a.isFull;
    if (!inSpan) {
      let d = phi - a.startAngle;
      if (d < 0) {
        d += TWO_PI;
      }
      inSpan = d <= a.sweep;
    }
    let cx: number;
    let cy: number;
    if (inSpan) {
      cx = a.radius * cosPhi;
      cy = a.radius * sinPhi;
    } else {
      const d1 = sq(this.px - a.sx) + sq(this.py - a.sy);
      const d2 = sq(this.px - a.ex) + sq(this.py - a.ey);
      if (d1 <= d2) {
        cx = a.sx;
        cy = a.sy;
      } else {
        cx = a.ex;
        cy = a.ey;
      }
    }
    return this.resolve(cx, cy, cosPhi, sinPhi, a.radius);
  }

  private contactSegment(rw: RadialWall): boolean {
    let t = (this.px - rw.sx) * rw.ux + (this.py - rw.sy) * rw.uy;
    if (t < 0.0) {
      t = 0.0;
    } else if (t > rw.length) {
      t = rw.length;
    }
    const cx = rw.sx + t * rw.ux;
    const cy = rw.sy + t * rw.uy;
    // запасная нормаль (центр шарика ровно на осевой линии): перпендикуляр к стенке, в сторону шарика
    const side = (this.px - rw.sx) * (-rw.uy) + (this.py - rw.sy) * rw.ux;
    const s = side >= 0.0 ? 1.0 : -1.0;
    return this.resolve(cx, cy, -rw.uy * s, rw.ux * s, 0.0);
  }

  /** Выталкивает шарик из капсулы стенки (ближайшая точка осевой линии cx,cy) и применяет импульс удара. */
  private resolve(cx: number, cy: number, fallbackNx: number, fallbackNy: number, curvatureRadius: number): boolean {
    const rc = this.contactRadius;
    const dx = this.px - cx;
    const dy = this.py - cy;
    const d2 = dx * dx + dy * dy;
    if (d2 >= rc * rc) {
      return false;
    }
    const d = Math.sqrt(d2);
    let nx: number;
    let ny: number;
    if (d > 1e-9) {
      nx = dx / d;
      ny = dy / d;
    } else {
      nx = fallbackNx;
      ny = fallbackNy;
    }

    const pen = rc - d;
    this.px += nx * pen;
    this.py += ny * pen;

    const vn = this.pvx * nx + this.pvy * ny;
    if (vn < 0.0) {
      const thr = curvatureRadius > 0.0 ? this.restBase + this.restCurv / curvatureRadius : this.restBase;
      const isImpact = -vn > thr;
      const e = isImpact ? this.config.restitution : 0.0;
      if (isImpact && -vn > this.impact) {
        this.impact = -vn;
      }
      this.pvx -= (1.0 + e) * vn * nx;
      this.pvy -= (1.0 + e) * vn * ny;
      // трение о стенку: касательный импульс ограничен μ·(нормальный импульс)
      const tx = -ny;
      const ty = nx;
      const vt = this.pvx * tx + this.pvy * ty;
      const maxDv = this.config.wallFriction * (1.0 + e) * (-vn);
      const dvt = Math.abs(vt) <= maxDv ? -vt : -Math.sign(vt) * maxDv;
      this.pvx += dvt * tx;
      this.pvy += dvt * ty;
    }
    return true;
  }
}

function sq(v: number): number {
  return v * v;
}
