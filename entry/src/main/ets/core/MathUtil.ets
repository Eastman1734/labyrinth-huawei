// Общие числовые помощники ядра. Код написан в подмножестве ArkTS (без any, деструктуризации,
// function-выражений, структурной типизации) и без единой зависимости от HarmonyOS API:
// поэтому те же файлы выполняются в Node.js для тестов на совпадение с оригиналом на Kotlin.

export const TWO_PI: number = 2.0 * Math.PI;
export const STANDARD_GRAVITY: number = 9.80665; // м/с²

/** Градусы → радианы ровно так же, как JDK 9+: angdeg * DEGREES_TO_RADIANS (а не angdeg / 180 * PI). */
export const DEGREES_TO_RADIANS: number = 0.017453292519943295;
export const RADIANS_TO_DEGREES: number = 57.29577951308232;

export function toRadians(deg: number): number {
  return deg * DEGREES_TO_RADIANS;
}

export function toDegrees(rad: number): number {
  return rad * RADIANS_TO_DEGREES;
}

/**
 * √(x²+y²). Намеренно не Math.hypot: реализации Math.hypot в JVM, V8 и ArkTS-рантайме различаются в последнем бите,
 * а sqrt и сложение/умножение IEEE-754 дают одинаковый результат везде. Для игровых величин (≪1e150) переполнения нет.
 */
export function hypot(x: number, y: number): number {
  return Math.sqrt(x * x + y * y);
}

/** Kotlin coerceIn для Double. */
export function clamp(v: number, lo: number, hi: number): number {
  return v < lo ? lo : (v > hi ? hi : v);
}

export function clampInt(v: number, lo: number, hi: number): number {
  return v < lo ? lo : (v > hi ? hi : v);
}

/** Kotlin Double.roundToInt(): округление «половина вверх» (как Math.round). */
export function roundToInt(v: number): number {
  return Math.round(v);
}

/** Целочисленное деление с усечением к нулю (Kotlin Int / Int). */
export function idiv(a: number, b: number): number {
  return Math.trunc(a / b);
}

export function sq(v: number): number {
  return v * v;
}
