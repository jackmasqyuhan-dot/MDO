export interface EmotionModifiers {
  attackRollBonus: number;
  allRollBonus: number;
  damageTakenFlat: number;
  damageDealtMult: number;
  damageTakenMult: number;
}

export interface EmotionState {
  level: number;
  currentStageClashes: number;
  greenPoints: number;
  redPoints: number;
  totalLevelsGainedInBattle: number;
}

const UPGRADE_THRESHOLDS: Record<number, number> = {
  1: 3,
  2: 5,
  3: 7,
  4: 7,
};

export function createEmotionState(): EmotionState {
  return {
    level: 1,
    currentStageClashes: 0,
    greenPoints: 0,
    redPoints: 0,
    totalLevelsGainedInBattle: 0,
  };
}

export function getNextEmotionThreshold(level: number): number {
  return UPGRADE_THRESHOLDS[level] ?? 0;
}

export function recordClash(state: EmotionState, isWin: boolean): { next: EmotionState; leveledUp: boolean } {
  const next: EmotionState = {
    ...state,
    greenPoints: state.greenPoints + (isWin ? 1 : 0),
    redPoints: state.redPoints + (isWin ? 0 : 1),
  };

  if (next.level >= 5) {
    return { next, leveledUp: false };
  }

  next.currentStageClashes += 1;
  const needed = UPGRADE_THRESHOLDS[next.level] ?? 999;
  if (next.currentStageClashes >= needed) {
    next.currentStageClashes -= needed;
    next.level += 1;
    next.totalLevelsGainedInBattle += 1;
    return { next, leveledUp: true };
  }

  return { next, leveledUp: false };
}

export function getSlotCount(state: EmotionState): number {
  if (state.level >= 5) return 3;
  if (state.level >= 3) return 2;
  return 1;
}

export function getRedRatio(state: EmotionState): number {
  const total = state.redPoints + state.greenPoints;
  if (total === 0) return 0.5;
  return state.redPoints / total;
}

export function getGreenRatio(state: EmotionState): number {
  const total = state.redPoints + state.greenPoints;
  if (total === 0) return 0.5;
  return state.greenPoints / total;
}

export function getEmotionModifiers(state: EmotionState): EmotionModifiers {
  const mods: EmotionModifiers = {
    attackRollBonus: 0,
    allRollBonus: 0,
    damageTakenFlat: 0,
    damageDealtMult: 1.0,
    damageTakenMult: 1.0,
  };

  const redDominant = getRedRatio(state) > 0.6;
  const greenDominant = getGreenRatio(state) > 0.6;

  if (state.level >= 3) {
    if (redDominant) {
      mods.attackRollBonus += 1;
      mods.damageTakenFlat += 2;
    } else if (greenDominant) {
      mods.damageTakenFlat -= 1;
    }
  }

  if (state.level >= 5) {
    if (redDominant) {
      mods.damageDealtMult *= 2.0;
      mods.damageTakenMult *= 2.0;
    } else if (greenDominant) {
      mods.allRollBonus += 2;
    }
  }

  return mods;
}

export function getExtraDraw(state: EmotionState): number {
  return state.level >= 3 ? 1 : 0;
}

export function getExtraEnergy(state: EmotionState): number {
  return state.level >= 5 ? 1 : 0;
}
