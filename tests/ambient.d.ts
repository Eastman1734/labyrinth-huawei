// Глобальные таймеры есть в среде выполнения ArkTS (setTimeout/clearTimeout/setInterval/clearInterval);
// для проверки типов вне DevEco объявляем их так же, как в lib ArkTS.
declare function setTimeout(handler: () => void, delay?: number): number;
declare function clearTimeout(id: number): void;
declare function setInterval(handler: () => void, delay?: number): number;
declare function clearInterval(id: number): void;
