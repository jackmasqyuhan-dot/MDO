import { CardData } from './types';

export const MAX_HAND_SIZE = 10;
export const MAX_RETAIN_COUNT = 2;
export const FIRST_TURN_DRAW = 4;
export const NORMAL_TURN_DRAW = 2;
export const BASE_ENERGY = 3;

export interface BattleDeckState {
  drawPile: CardData[];
  hand: CardData[];
  discardPile: CardData[];
  turnNumber: number;
  currentEnergy: number;
  reshuffledThisTurn: boolean;
}

function shuffle<T>(items: T[]): T[] {
  const arr = [...items];
  for (let i = arr.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [arr[i], arr[j]] = [arr[j], arr[i]];
  }
  return arr;
}

export function setupBattleDeck(fullDeck: CardData[]): BattleDeckState {
  return {
    drawPile: shuffle(fullDeck),
    hand: [],
    discardPile: [],
    turnNumber: 0,
    currentEnergy: 0,
    reshuffledThisTurn: false,
  };
}

export function drawCards(deck: BattleDeckState, count: number): BattleDeckState {
  let drawPile = [...deck.drawPile];
  const hand = [...deck.hand];
  let discardPile = [...deck.discardPile];
  let reshuffledThisTurn = deck.reshuffledThisTurn;

  for (let i = 0; i < count; i++) {
    if (hand.length >= MAX_HAND_SIZE) break;

    if (drawPile.length === 0) {
      if (discardPile.length > 0 && !reshuffledThisTurn) {
        drawPile = shuffle(discardPile);
        discardPile = [];
        reshuffledThisTurn = true;
      } else {
        break;
      }
    }

    const card = drawPile.pop();
    if (!card) break;
    hand.push(card);
  }

  return {
    ...deck,
    drawPile,
    hand,
    discardPile,
    reshuffledThisTurn,
  };
}

export function startDeckTurn(
  deck: BattleDeckState,
  emotion3MinionCount = 0,
  emotion5MinionCount = 0
): BattleDeckState {
  const turnNumber = deck.turnNumber + 1;
  const currentEnergy = BASE_ENERGY + emotion5MinionCount;
  const drawCount = turnNumber === 1 ? FIRST_TURN_DRAW : NORMAL_TURN_DRAW + emotion3MinionCount;

  return drawCards(
    {
      ...deck,
      turnNumber,
      currentEnergy,
      reshuffledThisTurn: false,
    },
    drawCount
  );
}

export function canPlayCard(
  deck: BattleDeckState,
  card: CardData,
  deadMinionIds: string[]
): { ok: boolean; reason: string } {
  if (card.cost > deck.currentEnergy) {
    return { ok: false, reason: `费用不足（需要 ${card.cost}，当前 ${deck.currentEnergy}）` };
  }

  if (card.ownerMinionId !== '' && deadMinionIds.includes(card.ownerMinionId)) {
    if (!card.usableWhenDead) {
      return { ok: false, reason: '所属爪牙已阵亡，该牌当前为废牌' };
    }
  }

  return { ok: true, reason: '' };
}

export function playCardFromHand(
  deck: BattleDeckState,
  handIndex: number,
  deadMinionIds: string[]
): { ok: boolean; reason?: string; card?: CardData; nextDeck: BattleDeckState } {
  if (handIndex < 0 || handIndex >= deck.hand.length) {
    return { ok: false, reason: '手牌索引无效', nextDeck: deck };
  }

  const card = deck.hand[handIndex];
  const check = canPlayCard(deck, card, deadMinionIds);
  if (!check.ok) {
    return { ok: false, reason: check.reason, nextDeck: deck };
  }

  const hand = [...deck.hand];
  hand.splice(handIndex, 1);

  return {
    ok: true,
    card,
    nextDeck: {
      ...deck,
      currentEnergy: deck.currentEnergy - card.cost,
      hand,
      discardPile: [...deck.discardPile, card],
    },
  };
}

export function endDeckTurn(deck: BattleDeckState, retainIndices: number[] = []): BattleDeckState {
  const kept: CardData[] = [];
  const discardPile = [...deck.discardPile];
  let retainUsed = 0;

  deck.hand.forEach((card, i) => {
    if (retainIndices.includes(i) && retainUsed < MAX_RETAIN_COUNT) {
      kept.push(card);
      retainUsed += 1;
    } else {
      discardPile.push(card);
    }
  });

  return {
    ...deck,
    hand: kept,
    discardPile,
  };
}
