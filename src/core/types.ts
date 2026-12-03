export enum DiceType {
  ATTACK = 'ATTACK',
  DEFENSE = 'DEFENSE',
  COUNTER = 'COUNTER',
}

export interface DiceData {
  diceType: DiceType;
  fixedValue: number;
  applyStatusId?: string;
  applyStatusStacks?: number;
}

export function getDiceTypeName(diceType: DiceType): string {
  switch (diceType) {
    case DiceType.ATTACK:
      return '进攻';
    case DiceType.DEFENSE:
      return '防御';
    case DiceType.COUNTER:
      return '反击';
    default:
      return '未知';
  }
}

export enum Rarity {
  COMMON = 'COMMON',
  RARE = 'RARE',
  EPIC = 'EPIC',
  SPECIAL = 'SPECIAL',
}

export interface CardData {
  uid: string;
  id: string;
  cardName: string;
  description: string;
  ownerMinionId: string;
  cost: number;
  rarity: Rarity;
  basePrice: number;
  canSell: boolean;
  needsClash: boolean;
  usableWhenDead: boolean;
  awakenEmotionLevel: number;
  isFaceDown: boolean;
  isMassAttack: boolean;
  diceList: DiceData[];
}

export function getCardSellPrice(card: CardData): number {
  if (!card.canSell) return 0;
  return Math.floor(card.basePrice * 0.5);
}

export function canTriggerAwakening(card: CardData, currentEmotionLevel: number): boolean {
  if (card.awakenEmotionLevel <= 0) return false;
  return currentEmotionLevel >= card.awakenEmotionLevel;
}

export function formatCardDesc(card: CardData): string {
  if (!card.needsClash) {
    if (card.id === 'sp_dead') return '非拼点：牌手格挡 +6（阵亡可用）';
    if (card.awakenEmotionLevel >= 5) return '超觉醒(5级)：格挡+4；达标力量+2、防长+1';
    if (card.awakenEmotionLevel >= 3) return '觉醒(3级)：格挡+4；达标力量+2、防长+1';
    return '非拼点 / 功能卡';
  }
  return card.diceList.map((d) => `${getDiceTypeName(d.diceType)} ${d.fixedValue}`).join(' / ');
}

export enum EnemyIntentType {
  UNILATERAL_ATTACK = 'UNILATERAL_ATTACK',
  APPLY_STATUS = 'APPLY_STATUS',
  GAIN_BLOCK = 'GAIN_BLOCK',
  BUFF_SELF = 'BUFF_SELF',
  SUMMON_MINION = 'SUMMON_MINION',
}

export interface EnemyIntentData {
  intentId: string;
  intentName: string;
  description: string;
  intentType: EnemyIntentType;
  cannotBeClashed: true;
  value: number;
  statusId: string;
  summonEnemyId: string;
}

export function getEnemyIntentSummary(intent: EnemyIntentData): string {
  switch (intent.intentType) {
    case EnemyIntentType.UNILATERAL_ATTACK:
      return `[单独意图·不可拼点] ${intent.intentName}：发动 ${intent.value} 点单方面攻击`;
    case EnemyIntentType.APPLY_STATUS:
      return `[单独意图·不可拼点] ${intent.intentName}：施加 ${intent.value} 层 ${intent.statusId}`;
    case EnemyIntentType.GAIN_BLOCK:
      return `[单独意图·不可拼点] ${intent.intentName}：获得 ${intent.value} 点格挡`;
    case EnemyIntentType.BUFF_SELF:
      return `[单独意图·不可拼点] ${intent.intentName}：自身获得 ${intent.value} 层 ${intent.statusId}`;
    case EnemyIntentType.SUMMON_MINION:
      return `[单独意图·不可拼点] ${intent.intentName}：召唤 ${intent.value} 名 ${intent.summonEnemyId}`;
    default:
      return `[单独意图] ${intent.intentName}`;
  }
}

export interface MinionConfig {
  id: string;
  name: string;
  role: string;
  maxHp: number;
  baseStrength: number;
  emotionTotalPoints: number;
  equipments: string[];
  hasExclusive: boolean;
  exclusiveName: string;
}

export type MapNodeType = 'npc' | 'combat' | 'event' | 'shop' | 'elite' | 'boss';

export interface MapNode {
  id: string;
  depth: number;
  name: string;
  type: MapNodeType;
  enemyTier?: string;
  unlocked: boolean;
  cleared: boolean;
  npc: string;
  next: string[];
}

export type BattleLogTone = 'info' | 'cyan' | 'lime' | 'salmon' | 'gold' | 'red' | 'magenta' | 'yellow';

export interface BattleLogEntry {
  id: number;
  text: string;
  tone: BattleLogTone;
}
