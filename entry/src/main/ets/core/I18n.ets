// ФАЙЛ СГЕНЕРИРОВАН tools/gen-i18n.mjs из оригинального I18n.kt — не править вручную.
import { formatTime } from './Progress';

/** Языки интерфейса. Порядок фиксирован: он же порядок колонок в таблице. */
export enum Lang {
  EN = 0,
  RU = 1,
  ES = 2,
  FR = 3,
  DE = 4,
  PT = 5,
  IT = 6,
  ZH = 7,
  JA = 8,
  KO = 9,
}

export const LANG_CODES: string[] = ["en", "ru", "es", "fr", "de", "pt", "it", "zh", "ja", "ko"];
export const LANG_NATIVE_NAMES: string[] = ["English", "Русский", "Español", "Français", "Deutsch", "Português", "Italiano", "中文", "日本語", "한국어"];
export const LANG_COUNT: number = 10;

/** Язык по коду локали («ru», «zh-Hans-CN», «ko»…): сравниваются первые 2 символа без учёта регистра; неизвестный — английский. */
export function langFromCode(code: string | null | undefined): Lang {
  if (code === null || code === undefined) {
    return Lang.EN;
  }
  const c = code.substring(0, 2).toLowerCase();
  for (let i = 0; i < LANG_CODES.length; i++) {
    if (LANG_CODES[i] === c) {
      return i as Lang;
    }
  }
  return Lang.EN;
}

/** Ключи строк интерфейса. */
export enum S {
  APP_NAME = 0,
  PLAY = 1,
  PLAY_FROM = 2,
  PLAY_LEVEL = 3,
  LEVELS = 4,
  LEVELS_DONE = 5,
  SETTINGS = 6,
  ABOUT = 7,
  SUPER_MODE = 8,
  SUPER_SUB = 9,
  SUPER_BEST = 10,
  SUPER_STREAK = 11,
  WATCH_ENDING = 12,
  BACK = 13,
  PAUSE = 14,
  RESUME = 15,
  RESTART = 16,
  TO_MENU = 17,
  TIER = 18,
  BEST = 19,
  NOT_DONE = 20,
  LEVEL_BANNER = 21,
  HOLD_STILL = 22,
  ZERO_SET = 23,
  TOO_STEEP = 24,
  DONE = 25,
  NEW_RECORD = 26,
  TAP_TO_START = 27,
  SECONDS = 28,
  G_SOUND = 29,
  G_CONTROL = 30,
  G_PHYSICS = 31,
  G_GRAPHICS = 32,
  G_POWER = 33,
  G_OTHER = 34,
  S_LANGUAGE = 35,
  S_MUSIC = 36,
  S_VIBRO = 37,
  S_VIBRO_THR = 38,
  S_VIBRO_STR = 39,
  S_SENSOR = 40,
  S_AUTOZERO = 41,
  S_GRAVITY = 42,
  S_WALLFRIC = 43,
  S_BOUNCE = 44,
  S_ROLLRES = 45,
  S_PARALLAX = 46,
  S_SENSOR_RATE = 47,
  S_IDLEGATE = 48,
  S_WALLBRIGHT = 49,
  S_LAYERS = 50,
  S_DEBUG = 51,
  S_RESET_SETTINGS = 52,
  S_RESET_PROGRESS = 53,
  V_AUTO = 54,
  V_ON = 55,
  V_OFF = 56,
  V_50HZ = 57,
  V_100HZ = 58,
  SUB_BEST_TIMES = 59,
  SUB_TAP_AGAIN = 60,
  ABOUT_VERSION = 61,
  ABOUT_AUTHORS = 62,
  ABOUT_LICENSE = 63,
  ABOUT_LICENSE_VALUE = 64,
  END_TITLE = 65,
  END_THE_END = 66,
  END_TRY_SUPER = 67,
  END_TAP = 68,
}

export const STRING_KEY_COUNT: number = 69;
export const AUTHORS: string = "Alex Balin & Claude";

// колонки: en, ru, es, fr, de, pt, it, zh, ja, ko
const TABLE: string[][] = [
  ["Labyrinth", "Лабиринт", "Laberinto", "Labyrinthe", "Labyrinth", "Labirinto", "Labirinto", "迷宫", "迷路", "미로"],
  ["Play", "Играть", "Jugar", "Jouer", "Spielen", "Jogar", "Gioca", "开始游戏", "プレイ", "플레이"],
  ["from level {0}", "с уровня {0}", "desde el nivel {0}", "dès le niveau {0}", "ab Level {0}", "do nível {0}", "dal livello {0}", "从第{0}关开始", "ステージ{0}から", "{0}단계부터"],
  ["level {0}", "уровень {0}", "nivel {0}", "niveau {0}", "Level {0}", "nível {0}", "livello {0}", "第{0}关", "ステージ{0}", "{0}단계"],
  ["Levels", "Уровни", "Niveles", "Niveaux", "Level", "Níveis", "Livelli", "关卡", "ステージ", "레벨"],
  ["{0} of {1} done", "пройдено {0} из {1}", "{0} de {1} superados", "{0} sur {1} réussis", "{0} von {1} geschafft", "{0} de {1} concluídos", "{0} di {1} completati", "已通关 {0}/{1}", "クリア {0}/{1}", "{0}/{1} 클리어"],
  ["Settings", "Настройки", "Ajustes", "Réglages", "Einstellungen", "Ajustes", "Impostazioni", "设置", "設定", "설정"],
  ["About", "О программе", "Acerca de", "À propos", "Info", "Sobre", "Info", "关于", "アプリ情報", "정보"],
  ["Super game", "Супер-игра", "Súper juego", "Super-jeu", "Super-Spiel", "Super jogo", "Super gioco", "超级模式", "スーパーモード", "슈퍼 모드"],
  ["endless hardest mazes", "бесконечные лабиринты", "laberintos sin fin", "labyrinthes infinis", "endlose Labyrinthe", "labirintos sem fim", "labirinti infiniti", "无尽高难迷宫", "無限の高難度迷路", "끝없는 미로"],
  ["best streak {0}", "рекорд серии {0}", "mejor racha {0}", "meilleure série {0}", "Rekordserie {0}", "melhor sequência {0}", "serie record {0}", "最长连续 {0}", "最高連続 {0}", "최고 연속 {0}"],
  ["Streak {0}", "Серия {0}", "Racha {0}", "Série {0}", "Serie {0}", "Sequência {0}", "Serie {0}", "连续 {0}", "連続 {0}", "연속 {0}"],
  ["Watch the ending", "Смотреть финал", "Ver el final", "Voir la fin", "Ende ansehen", "Ver o final", "Guarda il finale", "观看结局", "エンディング", "엔딩 보기"],
  ["‹ Back", "‹ Назад", "‹ Atrás", "‹ Retour", "‹ Zurück", "‹ Voltar", "‹ Indietro", "‹ 返回", "‹ 戻る", "‹ 뒤로"],
  ["Pause", "Пауза", "Pausa", "Pause", "Pause", "Pausa", "Pausa", "暂停", "一時停止", "일시정지"],
  ["Resume", "Продолжить", "Continuar", "Reprendre", "Weiter", "Continuar", "Riprendi", "继续", "再開", "계속"],
  ["Restart", "Заново", "Reiniciar", "Recommencer", "Neustart", "Reiniciar", "Ricomincia", "重新开始", "やり直す", "다시 시작"],
  ["To menu", "В меню", "Al menú", "Au menu", "Zum Menü", "Ao menu", "Al menu", "返回菜单", "メニューへ", "메뉴로"],
  ["Tier {0} · {1} rings", "Ступень {0} · {1} колец", "Etapa {0} · {1} anillos", "Palier {0} · {1} anneaux", "Stufe {0} · {1} Ringe", "Etapa {0} · {1} anéis", "Fase {0} · {1} anelli", "第{0}阶段 · {1}环", "第{0}段階 · {1}リング", "{0}단계 · {1}링"],
  ["best {0}", "лучшее {0}", "mejor {0}", "meilleur {0}", "Bestzeit {0}", "melhor {0}", "migliore {0}", "最佳 {0}", "ベスト {0}", "최고 {0}"],
  ["not completed", "не пройден", "sin superar", "non réussi", "nicht geschafft", "não concluído", "non completato", "未通关", "未クリア", "미클리어"],
  ["Level {0}", "Уровень {0}", "Nivel {0}", "Niveau {0}", "Level {0}", "Nível {0}", "Livello {0}", "第{0}关", "ステージ{0}", "{0}단계"],
  ["hold still…", "держите ровно…", "mantén firme…", "ne bougez pas…", "ruhig halten…", "segure firme…", "tieni fermo…", "请保持不动…", "動かさないで…", "가만히 계세요…"],
  ["zero set", "ноль принят", "cero fijado", "zéro défini", "Nullpunkt gesetzt", "zero definido", "zero impostato", "已校准", "基準を設定", "기준 설정됨"],
  ["tilt too steep", "слишком крутой наклон", "inclinación excesiva", "inclinaison trop forte", "zu stark geneigt", "inclinação excessiva", "inclinazione eccessiva", "倾斜过大", "傾きすぎです", "너무 기울었어요"],
  ["Done!", "Готово!", "¡Listo!", "Bravo !", "Geschafft!", "Pronto!", "Fatto!", "完成！", "クリア！", "완료!"],
  ["New record!", "Новый рекорд!", "¡Nuevo récord!", "Nouveau record !", "Neuer Rekord!", "Novo recorde!", "Nuovo record!", "新纪录！", "新記録！", "신기록!"],
  ["tap to start", "коснитесь, чтобы начать", "toca para empezar", "touchez pour commencer", "zum Start tippen", "toque para começar", "tocca per iniziare", "点按开始", "タップして開始", "탭하여 시작"],
  ["s", "с", "s", "s", "s", "s", "s", "秒", "秒", "초"],
  ["Sound & haptics", "Звук и вибро", "Sonido y vibración", "Son et vibration", "Ton & Haptik", "Som e vibração", "Audio e vibrazione", "声音与振动", "サウンドと振動", "소리 및 진동"],
  ["Controls", "Управление", "Control", "Commandes", "Steuerung", "Controle", "Controlli", "操控", "操作", "조작"],
  ["Physics", "Физика", "Física", "Physique", "Physik", "Física", "Fisica", "物理", "物理", "물리"],
  ["Graphics", "Графика", "Gráficos", "Graphismes", "Grafik", "Gráficos", "Grafica", "画面", "グラフィック", "그래픽"],
  ["Power", "Энергия", "Energía", "Énergie", "Energie", "Energia", "Energia", "省电", "省電力", "전원"],
  ["Other", "Прочее", "Otros", "Autres", "Sonstiges", "Outros", "Altro", "其他", "その他", "기타"],
  ["Language", "Язык", "Idioma", "Langue", "Sprache", "Idioma", "Lingua", "语言", "言語", "언어"],
  ["Music", "Музыка", "Música", "Musique", "Musik", "Música", "Musica", "音乐", "音楽", "음악"],
  ["Haptics on hits", "Вибро при ударах", "Vibración al chocar", "Vibration aux chocs", "Vibration bei Stößen", "Vibração nas batidas", "Vibrazione agli urti", "撞击振动", "衝突時の振動", "충돌 진동"],
  ["Haptic threshold, px/s", "Порог вибро, px/с", "Umbral vibración, px/s", "Seuil vibration, px/s", "Vibrationsschwelle, px/s", "Limite vibração, px/s", "Soglia vibrazione, px/s", "振动阈值 px/s", "振動のしきい値 px/s", "진동 기준 px/s"],
  ["Haptic strength", "Сила вибро", "Fuerza de vibración", "Force vibration", "Vibrationsstärke", "Força da vibração", "Forza vibrazione", "振动强度", "振動の強さ", "진동 세기"],
  ["Sensor: LIVE or CALM", "Датчик: LIVE или CALM", "Sensor: LIVE o CALM", "Capteur : LIVE ou CALM", "Sensor: LIVE oder CALM", "Sensor: LIVE ou CALM", "Sensore: LIVE o CALM", "传感器：LIVE 或 CALM", "センサー：LIVE / CALM", "센서: LIVE 또는 CALM"],
  ["Auto-zero at start", "Автонуль на старте", "Autocero al inicio", "Auto-zéro au départ", "Auto-Nullpunkt", "Zero automático", "Azzeramento auto", "起始自动校准", "開始時に自動校正", "시작 시 자동 보정"],
  ["Gravity ×", "Тяжесть ×", "Gravedad ×", "Gravité ×", "Schwerkraft ×", "Gravidade ×", "Gravità ×", "重力 ×", "重力 ×", "중력 ×"],
  ["Wall friction", "Трение о стенку", "Fricción de pared", "Frottement du mur", "Wandreibung", "Atrito da parede", "Attrito parete", "墙壁摩擦", "壁の摩擦", "벽 마찰"],
  ["Bounciness", "Упругость", "Elasticidad", "Élasticité", "Elastizität", "Elasticidade", "Elasticità", "弹性", "反発", "탄성"],
  ["Rolling resistance", "Сопротивление качению", "Resistencia a rodar", "Résistance au roulement", "Rollwiderstand", "Resistência ao rolar", "Resistenza al rotolamento", "滚动阻力", "転がり抵抗", "구름 저항"],
  ["Parallax ×", "Паралакс ×", "Paralaje ×", "Parallaxe ×", "Parallaxe ×", "Paralaxe ×", "Parallasse ×", "视差 ×", "視差 ×", "시차 ×"],
  ["Sensor rate", "Частота датчиков", "Frecuencia sensores", "Fréquence capteurs", "Sensorrate", "Taxa dos sensores", "Frequenza sensori", "传感器频率", "センサー頻度", "센서 주기"],
  ["Stop frames at rest", "Стоп кадров в покое", "Parar cuadros en reposo", "Pause images au repos", "Stopp bei Ruhe", "Parar quadros parado", "Stop frame a riposo", "静止时停帧", "静止時はコマ停止", "정지 시 프레임 중지"],
  ["Wall brightness", "Яркость стен", "Brillo de paredes", "Luminosité des murs", "Wandhelligkeit", "Brilho das paredes", "Luminosità pareti", "墙壁亮度", "壁の明るさ", "벽 밝기"],
  ["Wall layers", "Слои стенок", "Capas de pared", "Couches de mur", "Wandschichten", "Camadas da parede", "Strati parete", "墙壁层数", "壁のレイヤー数", "벽 레이어 수"],
  ["Diagnostics in game", "Диагностика в игре", "Diagnóstico en juego", "Diagnostic en jeu", "Diagnose im Spiel", "Diagnóstico no jogo", "Diagnostica in gioco", "游戏内诊断", "ゲーム内診断", "게임 내 진단"],
  ["Reset settings", "Сбросить настройки", "Restablecer ajustes", "Réinitialiser réglages", "Standardwerte", "Redefinir ajustes", "Ripristina impostazioni", "重置设置", "設定をリセット", "설정 초기화"],
  ["Reset progress", "Сбросить прогресс", "Borrar progreso", "Effacer progression", "Fortschritt löschen", "Apagar progresso", "Cancella progressi", "重置进度", "進行状況を消去", "진행 초기화"],
  ["Auto", "Авто", "Auto", "Auto", "Auto", "Auto", "Auto", "自动", "自動", "자동"],
  ["on", "вкл", "sí", "oui", "an", "sim", "on", "开", "オン", "켜짐"],
  ["off", "выкл", "no", "non", "aus", "não", "off", "关", "オフ", "꺼짐"],
  ["50 Hz ECO", "50 Гц ЭКО", "50 Hz ECO", "50 Hz ECO", "50 Hz ECO", "50 Hz ECO", "50 Hz ECO", "50 Hz 节能", "50 Hz 省電力", "50 Hz 절전"],
  ["100 Hz", "100 Гц", "100 Hz", "100 Hz", "100 Hz", "100 Hz", "100 Hz", "100 Hz", "100 Hz", "100 Hz"],
  ["best times", "лучшие времена", "mejores tiempos", "meilleurs temps", "Bestzeiten", "melhores tempos", "migliori tempi", "最佳时间", "ベストタイム", "최고 기록"],
  ["tap again", "нажмите ещё раз", "toca otra vez", "touchez encore", "nochmal tippen", "toque de novo", "tocca ancora", "再点一次", "もう一度タップ", "한 번 더 탭"],
  ["Version {0}", "Версия {0}", "Versión {0}", "Version {0}", "Version {0}", "Versão {0}", "Versione {0}", "版本 {0}", "バージョン {0}", "버전 {0}"],
  ["Authors", "Авторы", "Autores", "Auteurs", "Autoren", "Autores", "Autori", "作者", "作者", "제작자"],
  ["License", "Лицензия", "Licencia", "Licence", "Lizenz", "Licença", "Licenza", "许可", "ライセンス", "라이선스"],
  ["$1 per copy", "1 доллар за копию", "1 dólar por copia", "1 dollar par copie", "1 Dollar pro Kopie", "1 dólar por cópia", "1 dollaro a copia", "每份 1 美元", "1部につき1ドル", "사본당 1달러"],
  ["All levels complete!", "Все уровни пройдены!", "¡Todos los niveles superados!", "Tous les niveaux réussis !", "Alle Level geschafft!", "Todos os níveis concluídos!", "Tutti i livelli completati!", "全部通关！", "全ステージクリア！", "모든 레벨 클리어!"],
  ["The End", "Конец", "Fin", "Fin", "Ende", "Fim", "Fine", "完", "おわり", "끝"],
  ["Try the Super game!", "Попробуйте Супер-игру!", "¡Prueba el Súper juego!", "Essayez le Super-jeu !", "Probier das Super-Spiel!", "Experimente o Super jogo!", "Prova il Super gioco!", "试试超级模式！", "スーパーモードに挑戦！", "슈퍼 모드에 도전!"],
  ["tap to continue", "коснитесь, чтобы продолжить", "toca para continuar", "touchez pour continuer", "zum Fortfahren tippen", "toque para continuar", "tocca per continuare", "点按继续", "タップして続行", "탭하여 계속"],
];

export function rawStrings(key: S): string[] {
  return TABLE[key];
}

/** Строка на языке lang; подстановки {0}, {1}… (без локалезависимого format). */
export function tr(lang: Lang, key: S, args: string[] = []): string {
  let s = TABLE[key][lang];
  for (let i = 0; i < args.length; i++) {
    s = s.split('{' + i + '}').join(args[i]);
  }
  return s;
}

export class I18n {
  readonly lang: Lang;

  constructor(lang: Lang) {
    this.lang = lang;
  }

  t(key: S, args: string[] = []): string {
    return tr(this.lang, key, args);
  }

  /** Время прохождения: «12.3 с» / «12.3 s» / «12.3 秒»; от минуты — «1:15.0». */
  time(ms: number): string {
    return formatTime(ms, this.t(S.SECONDS));
  }
}
