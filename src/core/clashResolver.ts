import { CardData, DiceData, DiceType } from './types';

export interface SingleDiceResult {
  diceIndex?: number;
  outcome: 'a_win' | 'b_win' | 'tie' | 'skip';
  valA: number;
  valB: number;
  damageToA: number;
  damageToB: number;
  hpRemoveToA: number;
  hpRemoveToB: number;
  blockToA: number;
  blockToB: number;
  aDisappear: boolean;
  bDisappear: boolean;
}

export interface UnopposedDiceEntry {
  side: 'a' | 'b';
  dice: DiceData;
  finalValue: number;
}

export interface CardClashResult {
  steps: SingleDiceResult[];
  unopposed: UnopposedDiceEntry[];
  aCardDisappear: boolean;
  bCardDisappear: boolean;
}

export function resolveSingleDice(
  diceA: DiceData,
  diceB: DiceData,
  bonusA = 0,
  bonusB = 0
): SingleDiceResult {
  const valA = diceA.fixedValue + bonusA;
  const valB = diceB.fixedValue + bonusB;

  const result: SingleDiceResult = {
    outcome: 'tie',
    valA,
    valB,
    damageToA: 0,
    damageToB: 0,
    hpRemoveToA: 0,
    hpRemoveToB: 0,
    blockToA: 0,
    blockToB: 0,
    aDisappear: true,
    bDisappear: true,
  };

  const typeA = diceA.diceType;
  const typeB = diceB.diceType;

  if (typeA === DiceType.COUNTER && typeB === DiceType.COUNTER) {
    result.outcome = 'skip';
    result.aDisappear = false;
    result.bDisappear = false;
    return result;
  }

  if (valA === valB) {
    result.outcome = 'tie';
    return result;
  }

  const diff = Math.abs(valA - valB);
  const aWins = valA > valB;
  result.outcome = aWins ? 'a_win' : 'b_win';

  const winType = aWins ? typeA : typeB;
  const loseType = aWins ? typeB : typeA;

  switch (winType) {
    case DiceType.ATTACK:
      if (aWins) {
        result.damageToB = diff;
      } else {
        result.damageToA = diff;
      }
      break;
    case DiceType.DEFENSE: {
      const hpRemove = Math.floor(diff * 0.5);
      if (aWins) {
        result.blockToA = diff;
        result.hpRemoveToB = hpRemove;
      } else {
        result.blockToB = diff;
        result.hpRemoveToA = hpRemove;
      }
      break;
    }
    case DiceType.COUNTER:
      if (aWins) {
        result.damageToB = diff;
        if (loseType === DiceType.ATTACK) {
          result.aDisappear = false;
        }
      } else {
        result.damageToA = diff;
        if (loseType === DiceType.ATTACK) {
          result.bDisappear = false;
        }
      }
      break;
  }

  return result;
}

export function resolveCardClash(
  cardA: CardData,
  cardB: CardData,
  bonusAAttack = 0,
  bonusAAll = 0,
  bonusBAttack = 0,
  bonusBAll = 0
): CardClashResult {
  const steps: SingleDiceResult[] = [];
  const countA = cardA.diceList.length;
  const countB = cardB.diceList.length;
  const pairCount = Math.min(countA, countB);

  let aKeepCard = false;
  let bKeepCard = false;

  for (let i = 0; i < pairCount; i++) {
    const dA = cardA.diceList[i];
    const dB = cardB.diceList[i];
    const bA = bonusAAll + (dA.diceType === DiceType.ATTACK ? bonusAAttack : 0);
    const bB = bonusBAll + (dB.diceType === DiceType.ATTACK ? bonusBAttack : 0);

    const step = resolveSingleDice(dA, dB, bA, bB);
    step.diceIndex = i;
    steps.push(step);

    if (!step.aDisappear) aKeepCard = true;
    if (!step.bDisappear) bKeepCard = true;
  }

  const unopposed: UnopposedDiceEntry[] = [];
  if (countA > pairCount) {
    for (let i = pairCount; i < countA; i++) {
      const dA = cardA.diceList[i];
      const bA = bonusAAll + (dA.diceType === DiceType.ATTACK ? bonusAAttack : 0);
      unopposed.push({ side: 'a', dice: dA, finalValue: dA.fixedValue + bA });
    }
  } else if (countB > pairCount) {
    for (let i = pairCount; i < countB; i++) {
      const dB = cardB.diceList[i];
      const bB = bonusBAll + (dB.diceType === DiceType.ATTACK ? bonusBAttack : 0);
      unopposed.push({ side: 'b', dice: dB, finalValue: dB.fixedValue + bB });
    }
  }

  return {
    steps,
    unopposed,
    aCardDisappear: !aKeepCard,
    bCardDisappear: !bKeepCard,
  };
}

export function resolveUnilateralAttack(
  enemyDiceList: DiceData[],
  defenderStrength: number,
  enemyAttackBonus = 0
): { totalDamage: number } {
  let totalDamage = 0;
  let firstClashed = false;

  for (const d of enemyDiceList) {
    if (d.diceType !== DiceType.ATTACK) continue;
    const atkVal = d.fixedValue + enemyAttackBonus;
    if (!firstClashed) {
      firstClashed = true;
      totalDamage += Math.max(0, atkVal - defenderStrength);
    } else {
      totalDamage += atkVal;
    }
  }

  return { totalDamage };
}

export function advanceSlotQueue<T>(
  preloadedSlots: T[],
  currentPointer: number,
  cardDisappeared: boolean
): { slots: T[]; nextPointer: number; needReloadBatch: boolean } {
  const slots = [...preloadedSlots];
  let nextPointer = currentPointer;

  if (cardDisappeared) {
    if (currentPointer >= 0 && currentPointer < slots.length) {
      slots.splice(currentPointer, 1);
    }
  } else {
    nextPointer += 1;
  }

  const needReloadBatch = nextPointer >= slots.length;
  if (needReloadBatch) {
    nextPointer = 0;
  }

  return { slots, nextPointer, needReloadBatch };
}
