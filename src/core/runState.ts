import { CardData, DiceData, DiceType, MapNode, MinionConfig, Rarity } from './types';

export const EXCLUSIVE_GEAR_THRESHOLD = 12;
export const BOOSTER_PACK_PRICE = 30;
export const CUSTOM_EXCLUSIVE_PRICE = 250;
export const MIN_CARDS_PER_MINION = 4;

export interface RunStateData {
  playerHp: number;
  playerMaxHp: number;
  gold: number;
  minions: Record<string, MinionConfig>;
  masterDeck: CardData[];
  cardInventory: CardData[];
  lastNotice: string;
  relics: string[];
  mapNodes: MapNode[];
  triggeredEvents: string[];
  shopCustomUsedNodes: string[];
}

let cardUidCounter = 1;

function nextCardUid(): string {
  cardUidCounter += 1;
  return `card_${cardUidCounter}`;
}

function makeDice(diceType: DiceType, fixedValue: number): DiceData {
  return { diceType, fixedValue };
}

export function createInitialMinions(): Record<string, MinionConfig> {
  return {
    minion_ironwall: {
      id: 'minion_ironwall',
      name: '铁壁卫士',
      role: '防御成长核心（防赢永久+1防御点数）',
      maxHp: 18,
      baseStrength: 3,
      emotionTotalPoints: 0,
      equipments: [],
      hasExclusive: false,
      exclusiveName: '不朽壁垒徽记（防御骰子基础+2）',
    },
    minion_counter: {
      id: 'minion_counter',
      name: '反制护卫',
      role: '防反连携（擅长反击保留与清理多段进攻）',
      maxHp: 16,
      baseStrength: 4,
      emotionTotalPoints: 0,
      equipments: [],
      hasExclusive: false,
      exclusiveName: '镜反刃甲（反击骰子基础+2）',
    },
    minion_support: {
      id: 'minion_support',
      name: '共鸣辅助',
      role: '绿情绪与护盾支援（含阵亡可用应急牌）',
      maxHp: 15,
      baseStrength: 2,
      emotionTotalPoints: 0,
      equipments: [],
      hasExclusive: false,
      exclusiveName: '静谧回响铃（每回合开始牌手格挡+3）',
    },
  };
}

export function create16NodeMap(): MapNode[] {
  return [
    { id: 'n0', depth: 0, name: '入口据点', type: 'npc', unlocked: true, cleared: true, npc: '向导·诺亚：欢迎来到演武回廊。', next: ['n1', 'n2'] },
    { id: 'n1', depth: 1, name: '回廊哨兵 A', type: 'combat', enemyTier: 'mob_a', unlocked: false, cleared: false, npc: '战后哨兵残影：北侧藏有补给。', next: ['n3', 'n4'] },
    { id: 'n2', depth: 1, name: '回廊哨兵 B', type: 'combat', enemyTier: 'mob_b', unlocked: false, cleared: false, npc: '流浪铁匠：记得把用不上的牌卖掉换装备。', next: ['n4', 'n5'] },
    { id: 'n3', depth: 2, name: '事件·残破祭坛', type: 'event', unlocked: false, cleared: false, npc: '祭坛守卫：已献祭完毕。', next: ['n6'] },
    { id: 'n4', depth: 2, name: '事件·迷雾旅人(共享)', type: 'event', unlocked: false, cleared: false, npc: '迷雾旅人：我们之前已经交易过了。', next: ['n6', 'n7'] },
    { id: 'n5', depth: 2, name: '商店·前哨黑市', type: 'shop', unlocked: false, cleared: false, npc: '黑市商人：随时欢迎回头买卖。', next: ['n7'] },
    { id: 'n6', depth: 3, name: '巡逻卫队(双怪)', type: 'combat', enemyTier: 'mob_c', unlocked: false, cleared: false, npc: '倒下的旗手：前方有精英守门。', next: ['n8', 'n9'] },
    { id: 'n7', depth: 3, name: '灼热猎犬群', type: 'combat', enemyTier: 'mob_b', unlocked: false, cleared: false, npc: '猎犬驯兽师：火焰会考验你的格挡。', next: ['n9', 'n10'] },
    { id: 'n8', depth: 4, name: '精英·赤红执刑官', type: 'elite', enemyTier: 'elite_1', unlocked: false, cleared: false, npc: '执刑官残响：你的盾很硬。', next: ['n11'] },
    { id: 'n9', depth: 4, name: '事件·旧日书架', type: 'event', unlocked: false, cleared: false, npc: '司书投影：知识已归你所有。', next: ['n11', 'n12'] },
    { id: 'n10', depth: 4, name: '重甲巡卫', type: 'combat', enemyTier: 'mob_a', unlocked: false, cleared: false, npc: '巡卫队长：商店就在前面。', next: ['n12'] },
    { id: 'n11', depth: 5, name: '商店·深渊工坊', type: 'shop', unlocked: false, cleared: false, npc: '工坊大师：情感攒够了就来定制专属装备。', next: ['n13', 'n14'] },
    { id: 'n12', depth: 5, name: '深渊先锋', type: 'combat', enemyTier: 'mob_c', unlocked: false, cleared: false, npc: '先锋残影：Boss 就在终点。', next: ['n14'] },
    { id: 'n13', depth: 6, name: '精英·镜面审判者', type: 'elite', enemyTier: 'elite_2', unlocked: false, cleared: false, npc: '审判者：你已准备好面对演武者。', next: ['n15'] },
    { id: 'n14', depth: 6, name: '深渊守门人', type: 'combat', enemyTier: 'mob_b', unlocked: false, cleared: false, npc: '守门人：大门已为你敞开。', next: ['n15'] },
    { id: 'n15', depth: 7, name: '★BOSS·深渊演武者', type: 'boss', enemyTier: 'boss', unlocked: false, cleared: false, npc: '演武者：精彩的演出！', next: [] },
  ];
}

export function createInitialRunState(): RunStateData {
  return {
    playerHp: 30,
    playerMaxHp: 30,
    gold: 60,
    minions: createInitialMinions(),
    masterDeck: [],
    cardInventory: [],
    lastNotice: '',
    relics: [],
    mapNodes: create16NodeMap(),
    triggeredEvents: [],
    shopCustomUsedNodes: [],
  };
}

export function getMinionCardCount(run: RunStateData, minionId: string): number {
  return run.masterDeck.filter((c) => c.ownerMinionId === minionId).length;
}

export function getInventoryMinionCardCount(run: RunStateData, minionId: string): number {
  return run.cardInventory.filter((c) => c.ownerMinionId === minionId).length;
}

export function getActiveMinionIds(run: RunStateData): string[] {
  return Object.keys(run.minions).filter((mid) => getMinionCardCount(run, mid) >= MIN_CARDS_PER_MINION);
}

export function validateDeck(run: RunStateData): {
  ok: boolean;
  reason: string;
  incomplete: string[];
  active: string[];
} {
  const active: string[] = [];
  const incomplete: string[] = [];

  for (const mid of Object.keys(run.minions)) {
    const cnt = getMinionCardCount(run, mid);
    if (cnt >= MIN_CARDS_PER_MINION) {
      active.push(mid);
    } else if (cnt > 0) {
      incomplete.push(`${run.minions[mid].name}(${cnt}/${MIN_CARDS_PER_MINION})`);
    }
  }

  if (active.length === 0) {
    return {
      ok: false,
      reason: `至少需要 1 名爪牙编入 ≥${MIN_CARDS_PER_MINION} 张专属卡才能出战！`,
      incomplete,
      active,
    };
  }

  if (incomplete.length > 0) {
    return {
      ok: false,
      reason: `以下爪牙上场卡不足 ${MIN_CARDS_PER_MINION} 张，请补齐或撤回背包：${incomplete.join('、')}`,
      incomplete,
      active,
    };
  }

  return { ok: true, reason: '', incomplete, active };
}

export function canSellDeckCard(run: RunStateData, card: CardData): boolean {
  if (!card.canSell) return false;
  if (card.ownerMinionId === '') return true;
  return getMinionCardCount(run, card.ownerMinionId) > MIN_CARDS_PER_MINION;
}

export function isNodeReachable(run: RunStateData, nodeId: string): boolean {
  return run.mapNodes.some((n) => n.unlocked && n.next.includes(nodeId));
}

export function createCardFromPool(minionId: string, variantIdx: number): CardData {
  const base: CardData = {
    uid: nextCardUid(),
    id: '',
    cardName: '新卡牌',
    description: '',
    ownerMinionId: minionId,
    cost: 1,
    rarity: Rarity.COMMON,
    basePrice: 20,
    canSell: true,
    needsClash: true,
    usableWhenDead: false,
    awakenEmotionLevel: 0,
    isFaceDown: false,
    isMassAttack: false,
    diceList: [],
  };

  if (minionId === 'minion_ironwall') {
    switch (variantIdx % 4) {
      case 0:
        return { ...base, id: 'iw_def', cardName: '铁壁格挡', cost: 1, diceList: [makeDice(DiceType.DEFENSE, 7)] };
      case 1:
        return {
          ...base,
          id: 'iw_combo',
          cardName: '盾击连携',
          cost: 1,
          diceList: [makeDice(DiceType.DEFENSE, 6), makeDice(DiceType.ATTACK, 6)],
        };
      case 2:
        return {
          ...base,
          id: 'iw_awaken',
          cardName: '★铁壁觉醒(3级)',
          cost: 1,
          rarity: Rarity.RARE,
          basePrice: 40,
          needsClash: false,
          awakenEmotionLevel: 3,
        };
      default:
        return {
          ...base,
          id: 'iw_super',
          cardName: '★★不屈堡垒(5级)',
          cost: 2,
          rarity: Rarity.EPIC,
          basePrice: 60,
          needsClash: false,
          awakenEmotionLevel: 5,
        };
    }
  }

  if (minionId === 'minion_counter') {
    switch (variantIdx % 4) {
      case 0:
        return { ...base, id: 'ct_guard', cardName: '镜面反制', cost: 1, diceList: [makeDice(DiceType.COUNTER, 7)] };
      case 1:
        return {
          ...base,
          id: 'ct_twin',
          cardName: '防反二连',
          cost: 1,
          diceList: [makeDice(DiceType.DEFENSE, 5), makeDice(DiceType.COUNTER, 7)],
        };
      case 2:
        return {
          ...base,
          id: 'ct_awaken',
          cardName: '★镜刃觉醒(3级)',
          cost: 1,
          rarity: Rarity.RARE,
          basePrice: 40,
          needsClash: false,
          awakenEmotionLevel: 3,
        };
      default:
        return {
          ...base,
          id: 'ct_super',
          cardName: '★★绝反领域(5级)',
          cost: 2,
          rarity: Rarity.EPIC,
          basePrice: 60,
          needsClash: false,
          awakenEmotionLevel: 5,
        };
    }
  }

  if (minionId === 'minion_support') {
    switch (variantIdx % 4) {
      case 0:
        return {
          ...base,
          id: 'sp_shield',
          cardName: '共鸣护盾',
          cost: 1,
          diceList: [makeDice(DiceType.DEFENSE, 6), makeDice(DiceType.DEFENSE, 4)],
        };
      case 1:
        return {
          ...base,
          id: 'sp_dead',
          cardName: '残魂护佑(阵亡可用)',
          cost: 1,
          needsClash: false,
          usableWhenDead: true,
        };
      case 2:
        return {
          ...base,
          id: 'sp_awaken',
          cardName: '★共鸣觉醒(3级)',
          cost: 1,
          rarity: Rarity.RARE,
          basePrice: 40,
          needsClash: false,
          awakenEmotionLevel: 3,
        };
      default:
        return {
          ...base,
          id: 'sp_super',
          cardName: '★★圣域回响(5级)',
          cost: 2,
          rarity: Rarity.EPIC,
          basePrice: 60,
          needsClash: false,
          awakenEmotionLevel: 5,
        };
    }
  }

  const neutralBase: CardData = {
    ...base,
    ownerMinionId: '',
    basePrice: 30,
  };
  if (variantIdx % 2 === 0) {
    return { ...neutralBase, id: 'en_slash', cardName: '缴获·重斩', cost: 1, diceList: [makeDice(DiceType.ATTACK, 8)] };
  }
  return { ...neutralBase, id: 'en_aegis', cardName: '缴获·暗盾', cost: 1, diceList: [makeDice(DiceType.DEFENSE, 8)] };
}

export function makeEnemyCard(cardName: string, diceType: DiceType, fixedValue: number, isMassAttack = false): CardData {
  return {
    uid: nextCardUid(),
    id: `enemy_${cardName}`,
    cardName,
    description: '',
    ownerMinionId: '',
    cost: 0,
    rarity: Rarity.SPECIAL,
    basePrice: 0,
    canSell: false,
    needsClash: true,
    usableWhenDead: false,
    awakenEmotionLevel: 0,
    isFaceDown: false,
    isMassAttack,
    diceList: [makeDice(diceType, fixedValue)],
  };
}
