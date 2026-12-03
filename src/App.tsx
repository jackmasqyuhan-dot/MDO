import React, { useMemo, useRef, useState } from 'react';
import {
  Coins,
  Heart,
  Layers,
  Map as MapIcon,
  RotateCcw,
  Shield,
  ShoppingBag,
  Sparkles,
  Swords,
  Users,
  Zap,
} from 'lucide-react';
import {
  advanceSlotQueue,
  resolveCardClash,
  resolveUnilateralAttack,
} from './core/clashResolver';
import {
  BattleDeckState,
  canPlayCard,
  endDeckTurn,
  playCardFromHand,
  setupBattleDeck,
  startDeckTurn,
} from './core/deckManager';
import {
  createEmotionState,
  EmotionState,
  getEmotionModifiers,
  getExtraDraw,
  getExtraEnergy,
  recordClash,
} from './core/emotionManager';
import {
  BOOSTER_PACK_PRICE,
  canSellDeckCard,
  createCardFromPool,
  createInitialRunState,
  CUSTOM_EXCLUSIVE_PRICE,
  EXCLUSIVE_GEAR_THRESHOLD,
  getActiveMinionIds,
  getInventoryMinionCardCount,
  getMinionCardCount,
  isNodeReachable,
  makeEnemyCard,
  MIN_CARDS_PER_MINION,
  RunStateData,
  validateDeck,
} from './core/runState';
import {
  BattleLogEntry,
  BattleLogTone,
  canTriggerAwakening,
  CardData,
  DiceType,
  EnemyIntentData,
  EnemyIntentType,
  formatCardDesc,
  getCardSellPrice,
  getDiceTypeName,
  getEnemyIntentSummary,
  MapNode,
} from './core/types';

type ScreenType = 'draft' | 'map' | 'shop' | 'deck_editor' | 'battle' | 'event' | 'npc';

interface BattleMinion {
  id: string;
  name: string;
  hp: number;
  maxHp: number;
  block: number;
  strength: number;
  defGrowth: number;
  reviveCd: number;
  emotion: EmotionState;
  burn: number;
  hasExclusive: boolean;
}

interface BattleState {
  node: MapNode;
  deck: BattleDeckState;
  minions: BattleMinion[];
  playerBlock: number;
  enemyName: string;
  enemyHp: number;
  enemyMaxHp: number;
  enemyBlock: number;
  enemyStrength: number;
  enemyPhase: number;
  isBossBattle: boolean;
  isEliteBattle: boolean;
  enemySlots: CardData[];
  enemySlotPointer: number;
  enemyIntent: EnemyIntentData | null;
  logs: BattleLogEntry[];
  finished: boolean;
}

const LOG_TONE_CLASS: Record<BattleLogTone, string> = {
  info: 'text-slate-200',
  cyan: 'text-cyan-300',
  lime: 'text-emerald-300',
  salmon: 'text-rose-300',
  gold: 'text-amber-300 font-semibold',
  red: 'text-red-400 font-semibold',
  magenta: 'text-fuchsia-300 font-semibold',
  yellow: 'text-yellow-300',
};

function buildEnemyTurnActions(
  node: MapNode,
  isBossBattle: boolean,
  isEliteBattle: boolean,
  enemyPhase: number
): { enemySlots: CardData[]; enemyIntent: EnemyIntentData } {
  const enemySlots: CardData[] = [];

  if (isBossBattle) {
    if (enemyPhase === 1) {
      enemySlots.push(makeEnemyCard('重斩', DiceType.ATTACK, 6));
      enemySlots.push(makeEnemyCard('暗盾', DiceType.DEFENSE, 5));
    } else if (enemyPhase === 2) {
      enemySlots.push(makeEnemyCard('★深渊震荡(全场大招)', DiceType.ATTACK, 9, true));
      enemySlots.push(makeEnemyCard('连环斩', DiceType.ATTACK, 7));
    } else {
      enemySlots.push(makeEnemyCard('★终焉审判(终局大招)', DiceType.ATTACK, 11, true));
      enemySlots.push(makeEnemyCard('绝望重击', DiceType.ATTACK, 8));
    }
  } else {
    const baseVal = 5 + node.depth;
    enemySlots.push(makeEnemyCard('猛击', DiceType.ATTACK, baseVal));
    if (isEliteBattle) {
      enemySlots.push(makeEnemyCard('反制架势', DiceType.COUNTER, baseVal + 1));
    }
  }

  const enemyIntent: EnemyIntentData = {
    intentId: isBossBattle ? 'boss_pressure' : 'charge_burn',
    intentName: isBossBattle ? '深渊压迫' : '蓄力灼烧',
    description: '',
    intentType: EnemyIntentType.APPLY_STATUS,
    cannotBeClashed: true,
    value: isBossBattle ? 2 : 1,
    statusId: 'burn',
    summonEnemyId: '',
  };

  return { enemySlots, enemyIntent };
}

export default function App() {
  const [run, setRun] = useState<RunStateData>(() => createInitialRunState());
  const [screen, setScreen] = useState<ScreenType>('draft');

  // Starter draft state
  const [starterMinionId, setStarterMinionId] = useState<string>('minion_ironwall');
  const [draftStep, setDraftStep] = useState<number>(0);

  // Deck editor state
  const [editorReturnScreen, setEditorReturnScreen] = useState<'map' | 'shop'>('map');
  const [editorFilter, setEditorFilter] = useState<string>('all');

  // Active node / NPC / Event state
  const [activeNodeId, setActiveNodeId] = useState<string | null>(null);
  const [npcDialog, setNpcDialog] = useState<{ title: string; text: string }>({ title: '', text: '' });

  // Battle state
  const [battle, setBattle] = useState<BattleState | null>(null);
  const logIdRef = useRef<number>(1);

  const activeNode = useMemo(
    () => run.mapNodes.find((n) => n.id === activeNodeId) ?? null,
    [run.mapNodes, activeNodeId]
  );

  const activeMinionIds = useMemo(() => getActiveMinionIds(run), [run]);

  function makeLog(text: string, tone: BattleLogTone = 'info'): BattleLogEntry {
    const id = logIdRef.current++;
    return { id, text, tone };
  }

  function resetWholeRun() {
    setRun(createInitialRunState());
    setStarterMinionId('minion_ironwall');
    setDraftStep(0);
    setActiveNodeId(null);
    setBattle(null);
    setScreen('draft');
  }

  function getCardOwnerLabel(card: CardData): string {
    if (!card.ownerMinionId) return '通用';
    return run.minions[card.ownerMinionId]?.name ?? card.ownerMinionId;
  }

  function cardMatchesFilter(card: CardData, filterKey: string): boolean {
    if (filterKey === 'all') return true;
    if (filterKey === 'neutral') return card.ownerMinionId === '';
    return card.ownerMinionId === filterKey;
  }

  // ================= Starter Draft =================
  const draftOptions = useMemo(() => {
    if (draftStep < 1 || draftStep > 4) return [];
    return [0, 1, 2].map((optionI) => {
      const idx = (draftStep + optionI) % 4;
      return createCardFromPool(starterMinionId, idx);
    });
  }, [starterMinionId, draftStep]);

  function handleQuickStart() {
    const quickDeck: CardData[] = [0, 1, 2, 3].map((idx) =>
      createCardFromPool('minion_ironwall', idx)
    );
    setStarterMinionId('minion_ironwall');
    setRun((prev) => ({
      ...prev,
      masterDeck: quickDeck,
      lastNotice: '已快速完成开局构筑（铁壁卫士 4 张初始卡），选择节点开始探索！',
    }));
    setDraftStep(5);
    setScreen('map');
  }

  function handlePickDraftCard(card: CardData) {
    setRun((prev) => ({
      ...prev,
      masterDeck: [...prev.masterDeck, card],
    }));
    if (draftStep >= 4) {
      setDraftStep(5);
      setScreen('map');
    } else {
      setDraftStep((s) => s + 1);
    }
  }

  // ================= Map Navigation =================
  function handleMapNodeClick(node: MapNode) {
    setActiveNodeId(node.id);

    if (node.cleared) {
      if (node.type === 'shop') {
        setScreen('shop');
      } else {
        setNpcDialog({ title: node.name, text: node.npc });
        setScreen('npc');
      }
      return;
    }

    if (node.type === 'shop') {
      setRun((prev) => ({
        ...prev,
        mapNodes: prev.mapNodes.map((n) =>
          n.id === node.id ? { ...n, unlocked: true, cleared: true } : n
        ),
      }));
      setScreen('shop');
      return;
    }

    if (node.type === 'event') {
      const alreadyTriggered = run.triggeredEvents.includes(node.id);
      setRun((prev) => ({
        ...prev,
        mapNodes: prev.mapNodes.map((n) =>
          n.id === node.id ? { ...n, unlocked: true, cleared: true } : n
        ),
        triggeredEvents: alreadyTriggered
          ? prev.triggeredEvents
          : [...prev.triggeredEvents, node.id],
      }));
      if (alreadyTriggered) {
        setNpcDialog({ title: node.name, text: '该事件已被激活过，不再重复触发。' });
        setScreen('npc');
      } else {
        setScreen('event');
      }
      return;
    }

    startBattleForNode(node);
  }

  // ================= Battle Initialization & Loop =================
  function startBattleForNode(node: MapNode) {
    const check = validateDeck(run);
    if (!check.ok) {
      setRun((prev) => ({ ...prev, lastNotice: check.reason }));
      setEditorReturnScreen('map');
      setScreen('deck_editor');
      return;
    }

    const battleMinions: BattleMinion[] = check.active.map((mid) => {
      const cfg = run.minions[mid];
      return {
        id: mid,
        name: cfg.name,
        hp: cfg.maxHp,
        maxHp: cfg.maxHp,
        block: 0,
        strength: cfg.baseStrength,
        defGrowth: mid === 'minion_ironwall' && cfg.hasExclusive ? 2 : 0,
        reviveCd: 0,
        emotion: createEmotionState(),
        burn: 0,
        hasExclusive: cfg.hasExclusive,
      };
    });

    const tier = node.enemyTier ?? 'mob_a';
    const isBossBattle = tier === 'boss';
    const isEliteBattle = tier.startsWith('elite');
    const enemyMaxHp = isBossBattle ? 60 : isEliteBattle ? 36 : 22 + node.depth * 3;

    const initialDeck = setupBattleDeck(run.masterDeck);
    const logs: BattleLogEntry[] = [
      makeLog(
        `=== 遭遇 ${node.name}（HP:${enemyMaxHp}）！我方 ${battleMinions.length} 名爪牙同时上场 ===`,
        'cyan'
      ),
    ];

    const started = preparePlayerTurn({
      node,
      deck: initialDeck,
      minions: battleMinions,
      playerBlock: 0,
      enemyName: node.name,
      enemyHp: enemyMaxHp,
      enemyMaxHp,
      enemyBlock: 0,
      enemyStrength: 0,
      enemyPhase: 1,
      isBossBattle,
      isEliteBattle,
      enemySlots: [],
      enemySlotPointer: 0,
      enemyIntent: null,
      logs,
      finished: false,
    });

    setBattle(started);
    setScreen('battle');
  }

  function preparePlayerTurn(state: BattleState): BattleState {
    let playerBlock = 0;
    let e3Count = 0;
    let e5Count = 0;
    const logs = [...state.logs];

    const minions = state.minions.map((m) => {
      const next = { ...m, block: 0 };
      if (next.id === 'minion_support' && next.hasExclusive && next.reviveCd === 0) {
        playerBlock += 3;
      }
      if (next.reviveCd > 0) {
        next.reviveCd -= 1;
        if (next.reviveCd === 0) {
          next.hp = next.maxHp;
          logs.push(makeLog(`${next.name} 复活重返战场！`, 'lime'));
        }
      }
      if (next.reviveCd === 0) {
        e3Count += getExtraDraw(next.emotion);
        e5Count += getExtraEnergy(next.emotion);
      }
      return next;
    });

    const deck = startDeckTurn(state.deck, e3Count, e5Count);
    const { enemySlots, enemyIntent } = buildEnemyTurnActions(
      state.node,
      state.isBossBattle,
      state.isEliteBattle,
      state.enemyPhase
    );

    return {
      ...state,
      minions,
      playerBlock,
      enemyBlock: 0,
      deck,
      enemySlots,
      enemySlotPointer: 0,
      enemyIntent,
      logs,
    };
  }

  function handlePlayBattleCard(handIndex: number) {
    if (!battle || battle.finished) return;

    const deadIds = battle.minions.filter((m) => m.reviveCd > 0).map((m) => m.id);
    const playRes = playCardFromHand(battle.deck, handIndex, deadIds);
    if (!playRes.ok || !playRes.card) return;

    const card = playRes.card;
    const minions = battle.minions.map((m) => ({ ...m, emotion: { ...m.emotion } }));
    const logs = [...battle.logs];
    let playerBlock = battle.playerBlock;
    let enemyHp = battle.enemyHp;
    let enemyBlock = battle.enemyBlock;
    let enemyPhase = battle.enemyPhase;
    let enemySlots = [...battle.enemySlots];
    let enemySlotPointer = battle.enemySlotPointer;

    const findActorIndex = (): number => {
      const exact = minions.findIndex((m) => m.id === card.ownerMinionId && m.reviveCd === 0);
      if (exact !== -1) return exact;
      const alive = minions.findIndex((m) => m.reviveCd === 0);
      return alive !== -1 ? alive : 0;
    };

    const actorIdx = findActorIndex();
    if (actorIdx < 0 || actorIdx >= minions.length) return;
    const actor = minions[actorIdx];

    const applyHpRemoveEnemy = (amt: number) => {
      enemyHp = Math.max(0, enemyHp - amt);
      if (battle.isBossBattle) {
        if (enemyPhase === 1 && enemyHp <= 40) {
          enemyHp = 40;
          enemyPhase = 2;
          logs.push(makeLog('★★★ Boss 锁血进入二阶段！清除负面 + 舞台切换二阶段！★★★', 'magenta'));
        } else if (enemyPhase === 2 && enemyHp <= 20) {
          enemyHp = 20;
          enemyPhase = 3;
          logs.push(makeLog('★★★ Boss 锁血进入三阶段终局！舞台高潮开启！★★★', 'red'));
        }
      }
    };

    const hitEnemy = (dmg: number) => {
      if (dmg <= 0) return;
      const ab = Math.min(enemyBlock, dmg);
      enemyBlock -= ab;
      applyHpRemoveEnemy(dmg - ab);
    };

    const hitMinion = (m: BattleMinion, dmg: number) => {
      if (dmg <= 0 || m.reviveCd > 0) return;
      const ab = Math.min(m.block, dmg);
      m.block -= ab;
      m.hp = Math.max(0, m.hp - (dmg - ab));
      if (m.hp <= 0) {
        m.reviveCd = 2;
        logs.push(makeLog(`✖ ${m.name} 阵亡，2回合后复活`, 'red'));
      }
    };

    if (!card.needsClash) {
      if (card.id === 'sp_dead') {
        playerBlock += 6;
        logs.push(makeLog(`打出 [${card.cardName}]：牌手格挡+6`, 'cyan'));
      } else {
        actor.block += 4;
        if (canTriggerAwakening(card, actor.emotion.level)) {
          actor.strength += 2;
          actor.defGrowth += 1;
          logs.push(
            makeLog(`★ ${actor.name} 触发觉醒 [${card.cardName}]：力量+2、防御成长+1！`, 'gold')
          );
        } else {
          logs.push(makeLog(`打出 [${card.cardName}]（情感未达标，仅生效基础格挡+4）`, 'info'));
        }
      }
    } else if (enemySlots.length === 0) {
      for (const d of card.diceList) {
        if (d.diceType === DiceType.ATTACK) {
          hitEnemy(d.fixedValue + actor.strength);
        } else if (d.diceType === DiceType.DEFENSE) {
          actor.block += d.fixedValue + actor.defGrowth;
        }
      }
      logs.push(makeLog(`敌方空槽！${actor.name} 打出 [${card.cardName}] 直接命中！`, 'lime'));
    } else {
      const eCard = enemySlots[enemySlotPointer];
      const mods = getEmotionModifiers(actor.emotion);
      const cRes = resolveCardClash(
        card,
        eCard,
        actor.strength + mods.attackRollBonus,
        actor.defGrowth + mods.allRollBonus,
        battle.enemyStrength,
        0
      );

      for (const step of cRes.steps) {
        if (step.outcome === 'a_win') {
          const rec = recordClash(actor.emotion, true);
          actor.emotion = rec.next;
          if (rec.leveledUp) {
            logs.push(makeLog(`✦ ${actor.name} 情感提升至 Lv.${actor.emotion.level}！`, 'gold'));
          }
          if (step.blockToA > 0) {
            actor.block += step.blockToA;
            if (actor.id === 'minion_ironwall') {
              actor.defGrowth += 1;
            }
            applyHpRemoveEnemy(step.hpRemoveToB);
            logs.push(
              makeLog(
                `${actor.name} 防御胜(${step.valA} vs ${step.valB})：格挡+${step.blockToA}，生命移除-${step.hpRemoveToB}`,
                'lime'
              )
            );
          } else {
            hitEnemy(step.damageToB);
            logs.push(
              makeLog(
                `${actor.name} 拼点胜(${step.valA} vs ${step.valB})：造成 ${step.damageToB} 伤害`,
                'lime'
              )
            );
          }
        } else if (step.outcome === 'b_win') {
          const rec = recordClash(actor.emotion, false);
          actor.emotion = rec.next;
          if (rec.leveledUp) {
            logs.push(makeLog(`✦ ${actor.name} 情感提升至 Lv.${actor.emotion.level}！`, 'gold'));
          }
          if (step.damageToA > 0) {
            hitMinion(actor, step.damageToA);
            logs.push(
              makeLog(
                `${actor.name} 拼点败(${step.valA} vs ${step.valB})：受伤 ${step.damageToA}`,
                'salmon'
              )
            );
          }
        } else if (step.outcome === 'tie') {
          logs.push(makeLog(`${actor.name} 与敌方平局(${step.valA} vs ${step.valB})，双方抵消`, 'info'));
        } else if (step.outcome === 'skip') {
          logs.push(makeLog('反击 vs 反击：跳过拼点，双方保留', 'cyan'));
        }
      }

      for (const extra of cRes.unopposed) {
        if (extra.side === 'a') {
          if (extra.dice.diceType === DiceType.ATTACK || extra.dice.diceType === DiceType.COUNTER) {
            hitEnemy(extra.finalValue);
            logs.push(
              makeLog(
                `${actor.name} 追加单方面命中(${getDiceTypeName(extra.dice.diceType)})：造成 ${extra.finalValue} 伤害`,
                'lime'
              )
            );
          } else if (extra.dice.diceType === DiceType.DEFENSE) {
            actor.block += extra.finalValue;
            logs.push(makeLog(`${actor.name} 追加防御：格挡+${extra.finalValue}`, 'cyan'));
          }
        }
      }

      const q = advanceSlotQueue(enemySlots, enemySlotPointer, cRes.bCardDisappear);
      enemySlots = q.slots;
      enemySlotPointer = q.nextPointer;
    }

    let finished = false;
    if (enemyHp <= 0) {
      finished = true;
      logs.push(makeLog('🏆 战斗胜利！', 'gold'));
    }

    setBattle({
      ...battle,
      deck: playRes.nextDeck,
      minions,
      playerBlock,
      enemyHp,
      enemyBlock,
      enemyPhase,
      enemySlots,
      enemySlotPointer,
      logs,
      finished,
    });
  }

  function handleEndPlayerTurn() {
    if (!battle || battle.finished) return;

    const retainIndices = Array.from(
      { length: Math.min(2, battle.deck.hand.length) },
      (_, idx) => idx
    );
    const nextDeck = endDeckTurn(battle.deck, retainIndices);
    const minions = battle.minions.map((m) => ({ ...m }));
    const logs = [...battle.logs];
    let playerBlock = battle.playerBlock;
    let nextPlayerHp = run.playerHp;

    const hitMinion = (m: BattleMinion, dmg: number) => {
      if (dmg <= 0 || m.reviveCd > 0) return;
      const ab = Math.min(m.block, dmg);
      m.block -= ab;
      m.hp = Math.max(0, m.hp - (dmg - ab));
      if (m.hp <= 0) {
        m.reviveCd = 2;
        logs.push(makeLog(`✖ ${m.name} 阵亡，2回合后复活`, 'red'));
      }
    };

    const hitPlayer = (dmg: number) => {
      if (dmg <= 0) return;
      const ab = Math.min(playerBlock, dmg);
      playerBlock -= ab;
      nextPlayerHp = Math.max(0, nextPlayerHp - (dmg - ab));
    };

    const firstAliveMinion = () => minions.find((m) => m.reviveCd === 0) ?? null;

    for (const eCard of battle.enemySlots) {
      if (eCard.isMassAttack) {
        logs.push(
          makeLog(
            `⚠ ${battle.enemyName} 发动全场大招 [${eCard.cardName}]！与所有存活爪牙拼点！`,
            'red'
          )
        );
        for (const m of minions) {
          if (m.reviveCd === 0) {
            const u = resolveUnilateralAttack(eCard.diceList, m.strength, battle.enemyStrength);
            hitMinion(m, u.totalDamage);
            logs.push(makeLog(`  ${m.name} 以力量(${m.strength})拼点，受伤 ${u.totalDamage}`, 'salmon'));
          }
        }
        hitPlayer(4);
      } else {
        const target = firstAliveMinion();
        if (target) {
          const u = resolveUnilateralAttack(eCard.diceList, target.strength, battle.enemyStrength);
          hitMinion(target, u.totalDamage);
          logs.push(
            makeLog(
              `  ${battle.enemyName} 未拼点 [${eCard.cardName}] 击中 ${target.name} 受伤 ${u.totalDamage}`,
              'salmon'
            )
          );
        } else {
          hitPlayer(6);
          logs.push(makeLog(`  空槽！${battle.enemyName} 直接命中牌手受伤 6`, 'red'));
        }
      }
    }

    if (battle.enemyIntent) {
      logs.push(makeLog(`  ${getEnemyIntentSummary(battle.enemyIntent)}`, 'yellow'));
      const intentTarget = firstAliveMinion();
      if (intentTarget && battle.enemyIntent.intentType === EnemyIntentType.APPLY_STATUS) {
        intentTarget.burn += battle.enemyIntent.value;
      }
    }

    for (const m of minions) {
      if (m.reviveCd === 0 && m.burn > 0) {
        hitMinion(m, m.burn);
        logs.push(makeLog(`  🔥 ${m.name} 受到 ${m.burn} 点燃烧伤害`, 'salmon'));
        m.burn = Math.max(0, m.burn - 1);
      }
    }

    setRun((prev) => ({ ...prev, playerHp: nextPlayerHp }));

    let finished = false;
    if (battle.enemyHp <= 0) {
      finished = true;
      logs.push(makeLog('🏆 战斗胜利！', 'gold'));
    } else if (nextPlayerHp <= 0) {
      finished = true;
      logs.push(makeLog('💀 牌手生命归零，挑战失败！', 'red'));
    }

    const afterEnemy: BattleState = {
      ...battle,
      deck: nextDeck,
      minions,
      playerBlock,
      logs,
      finished,
    };

    setBattle(finished ? afterEnemy : preparePlayerTurn(afterEnemy));
  }

  function handleFinishBattleAndExit() {
    if (!battle) return;

    if (run.playerHp <= 0) {
      resetWholeRun();
      return;
    }

    let baseGold = battle.isBossBattle ? 120 : battle.isEliteBattle ? 80 : 45;
    if (run.relics.includes('演武怀表')) {
      baseGold = Math.round(baseGold * 1.3);
    }

    const dropCount = battle.minions.length * 2;
    const droppedCards: CardData[] = [];
    for (let i = 0; i < dropCount; i++) {
      if (i % 2 === 0) {
        const pick = battle.minions[i % battle.minions.length];
        droppedCards.push(createCardFromPool(pick.id, Math.floor(Math.random() * 4)));
      } else {
        droppedCards.push(createCardFromPool('', Math.floor(Math.random() * 2)));
      }
    }

    setRun((prev) => {
      const updatedMinions = { ...prev.minions };
      for (const bm of battle.minions) {
        const cfg = updatedMinions[bm.id];
        if (cfg) {
          updatedMinions[bm.id] = {
            ...cfg,
            emotionTotalPoints: cfg.emotionTotalPoints + bm.emotion.totalLevelsGainedInBattle,
          };
        }
      }

      return {
        ...prev,
        gold: prev.gold + baseGold,
        minions: updatedMinions,
        cardInventory: [...prev.cardInventory, ...droppedCards],
        mapNodes: prev.mapNodes.map((n) =>
          n.id === battle.node.id ? { ...n, unlocked: true, cleared: true } : n
        ),
        lastNotice: battle.isBossBattle
          ? `🎉 击败终局 Boss！获得 ${baseGold} 金币与 ${dropCount} 张掉落卡，欢迎继续探索其他路线或重开新局！`
          : `战斗胜利！获得 ${baseGold} 金币，掉落 ${dropCount} 张新卡已放入【背包】（可在卡组编辑器中编入出战）。`,
      };
    });

    setBattle(null);
    setScreen('map');
  }

  // ================= Stage Background =================
  const stageBgClass = useMemo(() => {
    if (screen === 'battle' && battle?.isBossBattle) {
      if (battle.enemyPhase === 3) return 'bg-[#2a0c0e]';
      if (battle.enemyPhase === 2) return 'bg-[#201024]';
    }
    if (screen === 'shop') return 'bg-[#191420]';
    return 'bg-[#0f141e]';
  }, [screen, battle]);

  const screenTitle = useMemo(() => {
    switch (screen) {
      case 'draft':
        return `开局构筑：选择初始爪牙与 4 次 3 选 1 卡牌（${Math.min(draftStep, 4)} / 4）`;
      case 'map':
        return '多路探索地图（16 节点 · 任意已解锁节点的相邻节点均可跳转）';
      case 'shop':
        return `商店：${activeNode?.name ?? '黑市'}`;
      case 'deck_editor':
        return `卡组编辑器（每名上场爪牙最少编入 ${MIN_CARDS_PER_MINION} 张专属卡）`;
      case 'battle':
        return battle
          ? `战斗：${battle.enemyName}${battle.isBossBattle ? ` 【单舞台阶段 ${battle.enemyPhase} / 3】` : ''}`
          : '战斗';
      case 'event':
        return `事件节点：${activeNode?.name ?? ''}`;
      case 'npc':
        return `NPC 回访：${npcDialog.title}`;
    }
  }, [screen, draftStep, activeNode, battle, npcDialog.title]);

  const deckValidation = useMemo(() => validateDeck(run), [run]);

  return (
    <div className={`min-h-screen ${stageBgClass} text-slate-100 transition-colors duration-300 flex flex-col`}>
      {/* Top Bar */}
      <header className="border-b border-slate-800/80 bg-slate-950/70 backdrop-blur px-5 py-3.5 flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-3">
          <span className="inline-flex items-center justify-center w-9 h-9 rounded-lg bg-amber-500/15 border border-amber-500/30 text-amber-300">
            <Swords className="w-5 h-5" />
          </span>
          <div>
            <div className="text-xs uppercase tracking-wider text-slate-400">TSG 演武回廊 · Web 可玩预览</div>
            <h1 className="text-lg font-semibold text-white leading-tight">{screenTitle}</h1>
          </div>
        </div>

        <div className="flex flex-wrap items-center gap-2.5 text-sm">
          <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-md bg-slate-900 border border-slate-800 text-rose-300">
            <Heart className="w-4 h-4" />
            牌手 {run.playerHp}/{run.playerMaxHp}
          </span>
          <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-md bg-slate-900 border border-slate-800 text-amber-300">
            <Coins className="w-4 h-4" />
            {run.gold} G
          </span>
          <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-md bg-slate-900 border border-slate-800 text-sky-300">
            <Users className="w-4 h-4" />
            出战 {activeMinionIds.length} 名
          </span>
          <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-md bg-slate-900 border border-slate-800 text-slate-200">
            <Layers className="w-4 h-4" />
            卡组 {run.masterDeck.length} / 背包 {run.cardInventory.length}
          </span>
          <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-md bg-slate-900 border border-slate-800 text-purple-300">
            <Sparkles className="w-4 h-4" />
            遗物 {run.relics.length}
          </span>
          <button
            onClick={resetWholeRun}
            className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-md bg-slate-800 hover:bg-slate-700 border border-slate-700 text-slate-200 cursor-pointer"
            title="重置本局"
          >
            <RotateCcw className="w-3.5 h-3.5" />
            重开
          </button>
        </div>
      </header>

      {/* Main Content */}
      <main className="flex-1 max-w-7xl w-full mx-auto px-5 py-5 flex flex-col gap-4">
        {/* ================= SCREEN 1: DRAFT ================= */}
        {screen === 'draft' && (
          <section className="flex flex-col gap-5">
            {draftStep === 0 && run.masterDeck.length === 0 ? (
              <>
                <p className="text-slate-300">
                  请选择你的首发爪牙（后续可在商店买扩展包凑齐 ≥4 张牌激活其他爪牙）：
                </p>
                <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
                  {Object.values(run.minions).map((m) => (
                    <button
                      key={m.id}
                      onClick={() => {
                        setStarterMinionId(m.id);
                        setDraftStep(1);
                      }}
                      className="text-left p-5 rounded-xl bg-slate-900/90 hover:bg-slate-800 border border-slate-700 hover:border-amber-400/70 transition cursor-pointer flex flex-col gap-2"
                    >
                      <div className="text-xl font-bold text-white">{m.name}</div>
                      <div className="flex gap-3 text-sm text-sky-300">
                        <span>HP: {m.maxHp}</span>
                        <span>力量: {m.baseStrength}</span>
                      </div>
                      <p className="text-sm text-slate-300 leading-relaxed">{m.role}</p>
                      <div className="text-xs text-amber-300/90 mt-auto pt-2 border-t border-slate-800">
                        专属：{m.exclusiveName}
                      </div>
                    </button>
                  ))}
                </div>
                <div>
                  <button
                    onClick={handleQuickStart}
                    className="inline-flex items-center gap-2 px-5 py-3 rounded-xl bg-amber-500 hover:bg-amber-400 text-slate-950 font-semibold cursor-pointer transition"
                  >
                    <Zap className="w-4 h-4" />
                    一键默认开局（铁壁卫士 + 4 张初始卡，直接进入 16 节点地图）
                  </button>
                </div>
              </>
            ) : (
              <>
                <p className="text-slate-200 text-base">
                  为 <span className="font-bold text-amber-300">[{run.minions[starterMinionId]?.name}]</span>{' '}
                  挑选第 <span className="font-bold">{draftStep} / 4</span> 张初始专属卡牌：
                </p>
                <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
                  {draftOptions.map((card, i) => (
                    <button
                      key={`${card.uid}_${i}`}
                      onClick={() => handlePickDraftCard(card)}
                      className="text-left p-5 rounded-xl bg-slate-900/90 hover:bg-slate-800 border border-slate-700 hover:border-emerald-400/70 transition cursor-pointer flex flex-col gap-2"
                    >
                      <div className="flex items-center justify-between gap-2">
                        <span className="text-lg font-bold text-white">{card.cardName}</span>
                        <span className="px-2 py-0.5 rounded bg-sky-500/20 text-sky-300 text-xs font-semibold">
                          费用 {card.cost}
                        </span>
                      </div>
                      <p className="text-sm text-slate-300">{formatCardDesc(card)}</p>
                    </button>
                  ))}
                </div>
              </>
            )}
          </section>
        )}

        {/* ================= SCREEN 2: MAP ================= */}
        {screen === 'map' && (
          <section className="flex flex-col gap-4">
            {/* Minion Status Summary */}
            <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
              {Object.values(run.minions).map((m) => {
                const deckCnt = getMinionCardCount(run, m.id);
                const invCnt = getInventoryMinionCardCount(run, m.id);
                const isActive = deckCnt >= MIN_CARDS_PER_MINION;
                return (
                  <div
                    key={m.id}
                    className={`p-3.5 rounded-xl border ${
                      isActive
                        ? 'bg-emerald-950/25 border-emerald-700/50'
                        : 'bg-slate-900/70 border-slate-800'
                    }`}
                  >
                    <div className="flex items-center justify-between">
                      <span className="font-semibold text-white">{m.name}</span>
                      <span
                        className={`text-xs px-2 py-0.5 rounded ${
                          isActive
                            ? 'bg-emerald-500/20 text-emerald-300'
                            : 'bg-slate-800 text-slate-400'
                        }`}
                      >
                        {isActive ? '已出战' : '未上场(需≥4卡)'}
                      </span>
                    </div>
                    <div className="mt-1.5 text-xs text-slate-300 flex flex-wrap gap-x-3 gap-y-1">
                      <span>上场卡 {deckCnt} / 背包 {invCnt}</span>
                      <span>
                        情感 {m.emotionTotalPoints}/{EXCLUSIVE_GEAR_THRESHOLD}
                      </span>
                      <span>装备 {m.equipments.length}/3</span>
                    </div>
                  </div>
                );
              })}
            </div>

            {/* Action Bar */}
            <div className="flex flex-wrap items-center gap-3">
              <button
                onClick={() => {
                  setEditorReturnScreen('map');
                  setScreen('deck_editor');
                }}
                className="inline-flex items-center gap-2 px-4 py-2.5 rounded-lg bg-sky-600 hover:bg-sky-500 text-white font-medium cursor-pointer transition"
              >
                <Layers className="w-4 h-4" />
                卡组编辑器（出战 {run.masterDeck.length} 张 / 背包 {run.cardInventory.length} 张）
              </button>
              {run.lastNotice && (
                <div className="flex-1 min-w-[260px] px-3.5 py-2 rounded-lg bg-emerald-950/40 border border-emerald-700/40 text-emerald-300 text-sm">
                  提示：{run.lastNotice}
                </div>
              )}
            </div>

            {/* 16-Node Depth Map */}
            <div className="flex flex-col gap-3">
              {[0, 1, 2, 3, 4, 5, 6, 7].map((depth) => {
                const nodes = run.mapNodes.filter((n) => n.depth === depth);
                return (
                  <div
                    key={depth}
                    className="flex flex-col sm:flex-row sm:items-center gap-2.5 p-3 rounded-xl bg-slate-900/60 border border-slate-800/80"
                  >
                    <div className="w-20 shrink-0 text-xs font-semibold uppercase tracking-wider text-slate-400">
                      深度 {depth}
                    </div>
                    <div className="flex-1 grid grid-cols-1 sm:grid-cols-3 gap-2.5">
                      {nodes.map((node) => {
                        const reachable = isNodeReachable(run, node.id);
                        const disabled = !node.cleared && !reachable;
                        const statusTag = node.cleared
                          ? node.type === 'shop'
                            ? '已解锁 · 可进商店'
                            : '已解锁 · NPC 回访'
                          : reachable
                            ? '▶ 可前往'
                            : '未解锁';

                        let accent = 'border-slate-700 bg-slate-900 hover:border-sky-400';
                        if (node.type === 'boss') {
                          accent = 'border-red-700/70 bg-red-950/30 hover:border-red-400';
                        } else if (node.type === 'elite') {
                          accent = 'border-amber-700/70 bg-amber-950/25 hover:border-amber-400';
                        } else if (node.type === 'shop') {
                          accent = 'border-purple-700/70 bg-purple-950/25 hover:border-purple-400';
                        } else if (node.type === 'event') {
                          accent = 'border-cyan-700/60 bg-cyan-950/20 hover:border-cyan-400';
                        }

                        return (
                          <button
                            key={node.id}
                            disabled={disabled}
                            onClick={() => handleMapNodeClick(node)}
                            className={`text-left px-3.5 py-2.5 rounded-lg border transition ${
                              disabled
                                ? 'opacity-40 cursor-not-allowed border-slate-800 bg-slate-950/50'
                                : `${accent} cursor-pointer`
                            }`}
                          >
                            <div className="font-semibold text-sm text-white flex items-center justify-between gap-2">
                              <span>{node.name}</span>
                              {node.cleared && (
                                <span className="text-[11px] text-emerald-300">✓</span>
                              )}
                            </div>
                            <div className="text-xs text-slate-300 mt-0.5">{statusTag}</div>
                          </button>
                        );
                      })}
                    </div>
                  </div>
                );
              })}
            </div>
          </section>
        )}

        {/* ================= SCREEN: NPC DIALOG ================= */}
        {screen === 'npc' && (
          <section className="max-w-2xl p-6 rounded-xl bg-slate-900 border border-slate-800 flex flex-col gap-4">
            <p className="text-lg text-slate-100 leading-relaxed">{npcDialog.text}</p>
            <p className="text-sm text-slate-400">（已解锁节点仅保留剧情 NPC，不重复战斗）</p>
            <div>
              <button
                onClick={() => setScreen('map')}
                className="px-4 py-2.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600 text-white cursor-pointer"
              >
                返回地图
              </button>
            </div>
          </section>
        )}

        {/* ================= SCREEN: EVENT ================= */}
        {screen === 'event' && activeNode && (
          <section className="max-w-2xl p-6 rounded-xl bg-slate-900 border border-cyan-800/50 flex flex-col gap-4">
            <p className="text-base text-slate-200">
              你在节点 <span className="text-cyan-300 font-semibold">[{activeNode.name}]</span>{' '}
              遇到了奇遇，请选择一项奖励：
            </p>
            <div className="flex flex-col gap-2.5">
              <button
                onClick={() => {
                  setRun((prev) => ({
                    ...prev,
                    gold: prev.gold + 80,
                    lastNotice: '事件奖励：获得 80 金币。',
                  }));
                  setScreen('map');
                }}
                className="text-left px-4 py-3 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 hover:border-amber-400 text-white cursor-pointer"
              >
                1. 搜刮遗物箱：获得 80 金币
              </button>
              <button
                onClick={() => {
                  setRun((prev) => ({
                    ...prev,
                    playerHp: Math.min(prev.playerMaxHp, prev.playerHp + 8),
                    lastNotice: '事件奖励：牌手恢复 8 点生命。',
                  }));
                  setScreen('map');
                }}
                className="text-left px-4 py-3 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 hover:border-emerald-400 text-white cursor-pointer"
              >
                2. 休整包扎：牌手恢复 8 点生命
              </button>
              <button
                onClick={() => {
                  setRun((prev) => {
                    const updated = { ...prev.minions };
                    for (const mid of Object.keys(updated)) {
                      updated[mid] = {
                        ...updated[mid],
                        emotionTotalPoints: updated[mid].emotionTotalPoints + 3,
                      };
                    }
                    return {
                      ...prev,
                      minions: updated,
                      lastNotice: '事件奖励：全队爪牙情感累计 +3 点。',
                    };
                  });
                  setScreen('map');
                }}
                className="text-left px-4 py-3 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 hover:border-fuchsia-400 text-white cursor-pointer"
              >
                3. 战意共鸣：全队爪牙情感累计 +3 点
              </button>
            </div>
          </section>
        )}

        {/* ================= SCREEN 3: SHOP ================= */}
        {screen === 'shop' && (
          <section className="flex flex-col gap-5">
            {run.lastNotice && (
              <div className="px-4 py-2.5 rounded-lg bg-emerald-950/40 border border-emerald-700/40 text-emerald-300 text-sm">
                提示：{run.lastNotice}
              </div>
            )}

            {/* 1. Booster Packs */}
            <div className="p-4 rounded-xl bg-slate-900/80 border border-slate-800 flex flex-col gap-3">
              <div className="font-semibold text-amber-300 flex items-center gap-2">
                <ShoppingBag className="w-4 h-4" />
                1. 扩展卡包（30 金币 / 无限购买，每次随机获得 5 张卡放入背包）
              </div>
              <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
                {Object.values(run.minions).map((m) => (
                  <button
                    key={m.id}
                    disabled={run.gold < BOOSTER_PACK_PRICE}
                    onClick={() => {
                      const newCards = Array.from({ length: 5 }, () =>
                        createCardFromPool(m.id, Math.floor(Math.random() * 4))
                      );
                      setRun((prev) => ({
                        ...prev,
                        gold: prev.gold - BOOSTER_PACK_PRICE,
                        cardInventory: [...prev.cardInventory, ...newCards],
                        lastNotice: `已购买 [${m.name}] 扩展包，5 张新卡已放入【背包】（当前背包共 ${prev.cardInventory.length + 5} 张）！`,
                      }));
                    }}
                    className="px-4 py-3 rounded-lg bg-slate-800 hover:bg-slate-700 disabled:opacity-40 disabled:cursor-not-allowed border border-slate-700 text-white text-sm font-medium cursor-pointer"
                  >
                    购买 [{m.name}] 扩展包 ({BOOSTER_PACK_PRICE}G)
                  </button>
                ))}
              </div>
            </div>

            {/* 2. Public Gear & Relics */}
            <div className="p-4 rounded-xl bg-slate-900/80 border border-slate-800 flex flex-col gap-3">
              <div className="font-semibold text-sky-300">2. 公共装备与遗物</div>
              <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
                <button
                  disabled={run.gold < 60 || run.minions.minion_ironwall.equipments.length >= 3}
                  onClick={() => {
                    setRun((prev) => ({
                      ...prev,
                      gold: prev.gold - 60,
                      minions: {
                        ...prev.minions,
                        minion_ironwall: {
                          ...prev.minions.minion_ironwall,
                          equipments: [...prev.minions.minion_ironwall.equipments, '精钢护手'],
                          baseStrength: prev.minions.minion_ironwall.baseStrength + 1,
                        },
                      },
                      lastNotice: '已购入【精钢护手】：铁壁卫士力量 +1。',
                    }));
                  }}
                  className="px-4 py-3 rounded-lg bg-slate-800 hover:bg-slate-700 disabled:opacity-40 disabled:cursor-not-allowed border border-slate-700 text-white text-sm cursor-pointer"
                >
                  Lv.2 精钢护手 (60G): 铁壁力量+1
                </button>

                <button
                  disabled={run.gold < 150}
                  onClick={() => {
                    setRun((prev) => {
                      const updated = { ...prev.minions };
                      for (const mid of Object.keys(updated)) {
                        updated[mid] = { ...updated[mid], maxHp: updated[mid].maxHp + 4 };
                      }
                      return {
                        ...prev,
                        gold: prev.gold - 150,
                        minions: updated,
                        lastNotice: '已购入【泰坦重甲】：全队爪牙最大 HP +4。',
                      };
                    });
                  }}
                  className="px-4 py-3 rounded-lg bg-slate-800 hover:bg-slate-700 disabled:opacity-40 disabled:cursor-not-allowed border border-slate-700 text-white text-sm cursor-pointer"
                >
                  Lv.5 泰坦重甲 (150G): 全队爪牙最大HP+4
                </button>

                <button
                  disabled={run.gold < 220 || run.relics.includes('演武怀表')}
                  onClick={() => {
                    setRun((prev) => ({
                      ...prev,
                      gold: prev.gold - 220,
                      relics: [...prev.relics, '演武怀表'],
                      lastNotice: '已购入遗物【演武怀表】：战后金币奖励 +30%。',
                    }));
                  }}
                  className="px-4 py-3 rounded-lg bg-slate-800 hover:bg-slate-700 disabled:opacity-40 disabled:cursor-not-allowed border border-slate-700 text-white text-sm cursor-pointer"
                >
                  遗物·演武怀表 (220G): 战后金币+30%
                </button>
              </div>
            </div>

            {/* 3. Exclusive Gear Customization */}
            {(() => {
              const shopId = activeNode?.id ?? 'shop';
              const shopUsed = run.shopCustomUsedNodes.includes(shopId);
              return (
                <div className="p-4 rounded-xl bg-slate-900/80 border border-slate-800 flex flex-col gap-3">
                  <div className="font-semibold text-fuchsia-300">
                    3. 专属装备定制（{CUSTOM_EXCLUSIVE_PRICE}G · 情感累计 ≥ {EXCLUSIVE_GEAR_THRESHOLD} 点 · 本商店限 1 次，已用={shopUsed ? '是' : '否'}）
                  </div>
                  <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
                    {Object.values(run.minions).map((m) => {
                      const disabled =
                        shopUsed ||
                        m.hasExclusive ||
                        run.gold < CUSTOM_EXCLUSIVE_PRICE ||
                        m.emotionTotalPoints < EXCLUSIVE_GEAR_THRESHOLD;
                      return (
                        <button
                          key={m.id}
                          disabled={disabled}
                          onClick={() => {
                            setRun((prev) => ({
                              ...prev,
                              gold: prev.gold - CUSTOM_EXCLUSIVE_PRICE,
                              minions: {
                                ...prev.minions,
                                [m.id]: {
                                  ...prev.minions[m.id],
                                  hasExclusive: true,
                                  equipments: [...prev.minions[m.id].equipments, m.exclusiveName],
                                },
                              },
                              shopCustomUsedNodes: [...prev.shopCustomUsedNodes, shopId],
                              lastNotice: `已为 ${m.name} 定制专属装备：${m.exclusiveName}`,
                            }));
                          }}
                          className="px-4 py-3 rounded-lg bg-slate-800 hover:bg-slate-700 disabled:opacity-40 disabled:cursor-not-allowed border border-slate-700 text-white text-sm cursor-pointer"
                        >
                          定制 {m.name} 专属 ({m.emotionTotalPoints}/{EXCLUSIVE_GEAR_THRESHOLD} 情感)
                        </button>
                      );
                    })}
                  </div>
                </div>
              );
            })()}

            {/* 4. Sell Cards */}
            <div className="p-4 rounded-xl bg-slate-900/80 border border-slate-800 flex flex-col gap-3">
              <div className="font-semibold text-emerald-300">
                4. 回收卡牌（按 50% 回收换金币；背包卡可自由卖出，出战卡需保留每名上场爪牙 ≥4 张）
              </div>
              <div className="grid grid-cols-2 md:grid-cols-4 gap-2">
                {run.cardInventory.map((c) => (
                  <button
                    key={c.uid}
                    disabled={!c.canSell}
                    onClick={() => {
                      const price = getCardSellPrice(c);
                      setRun((prev) => ({
                        ...prev,
                        gold: prev.gold + price,
                        cardInventory: prev.cardInventory.filter((item) => item.uid !== c.uid),
                        lastNotice: `已出售背包卡牌 [${c.cardName}]，获得 ${price} 金币。`,
                      }));
                    }}
                    className="px-3 py-2 rounded-lg bg-slate-800 hover:bg-slate-700 disabled:opacity-40 border border-slate-700 text-xs text-left text-slate-100 cursor-pointer"
                  >
                    [背包] 卖 {c.cardName} (+{getCardSellPrice(c)}G)
                  </button>
                ))}
                {run.masterDeck.map((c) => {
                  const canSell = canSellDeckCard(run, c);
                  return (
                    <button
                      key={c.uid}
                      disabled={!canSell}
                      onClick={() => {
                        const price = getCardSellPrice(c);
                        setRun((prev) => ({
                          ...prev,
                          gold: prev.gold + price,
                          masterDeck: prev.masterDeck.filter((item) => item.uid !== c.uid),
                          lastNotice: `已出售出战卡牌 [${c.cardName}]，获得 ${price} 金币。`,
                        }));
                      }}
                      className="px-3 py-2 rounded-lg bg-slate-800/70 hover:bg-slate-700 disabled:opacity-35 disabled:cursor-not-allowed border border-slate-700 text-xs text-left text-slate-200 cursor-pointer"
                    >
                      [出战] 卖 {c.cardName} (+{getCardSellPrice(c)}G)
                    </button>
                  );
                })}
              </div>
            </div>

            <div className="flex flex-wrap gap-3">
              <button
                onClick={() => {
                  setEditorReturnScreen('shop');
                  setScreen('deck_editor');
                }}
                className="px-4 py-2.5 rounded-lg bg-sky-600 hover:bg-sky-500 text-white font-medium cursor-pointer"
              >
                打开卡组编辑器（出战 {run.masterDeck.length} / 背包 {run.cardInventory.length}）
              </button>
              <button
                onClick={() => setScreen('map')}
                className="px-4 py-2.5 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-600 text-white cursor-pointer"
              >
                离开商店，返回地图
              </button>
            </div>
          </section>
        )}

        {/* ================= SCREEN 3.5: DECK EDITOR ================= */}
        {screen === 'deck_editor' && (
          <section className="flex flex-col gap-4">
            <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
              {Object.values(run.minions).map((m) => {
                const deckCnt = getMinionCardCount(run, m.id);
                const invCnt = getInventoryMinionCardCount(run, m.id);
                const tag =
                  deckCnt >= MIN_CARDS_PER_MINION
                    ? '✓ 已激活出战'
                    : deckCnt > 0
                      ? `⚠ 不足 ${MIN_CARDS_PER_MINION} 张`
                      : '未上场';
                return (
                  <div
                    key={m.id}
                    className="p-3 rounded-lg bg-slate-900 border border-slate-800 text-sm flex items-center justify-between"
                  >
                    <span className="font-semibold text-white">{m.name}</span>
                    <span className="text-xs text-slate-300">
                      上场 {deckCnt} [{tag}] · 背包 {invCnt}
                    </span>
                  </div>
                );
              })}
            </div>

            <div
              className={`px-4 py-2.5 rounded-lg border text-sm ${
                deckValidation.ok
                  ? 'bg-emerald-950/35 border-emerald-700/50 text-emerald-300'
                  : 'bg-rose-950/35 border-rose-700/50 text-rose-300'
              }`}
            >
              {deckValidation.ok
                ? `✓ 当前出战卡组合法（共 ${deckValidation.active.length} 名爪牙出战，总计 ${run.masterDeck.length} 张出战卡），点击卡牌可在出战卡组与背包间移动。`
                : `✖ ${deckValidation.reason}`}
            </div>

            {/* Filter Bar */}
            <div className="flex flex-wrap gap-2">
              {[
                ['all', '全部'],
                ['minion_ironwall', '铁壁卫士'],
                ['minion_counter', '反制护卫'],
                ['minion_support', '共鸣辅助'],
                ['neutral', '通用/缴获卡'],
              ].map(([key, label]) => (
                <button
                  key={key}
                  onClick={() => setEditorFilter(key)}
                  className={`px-3 py-1.5 rounded-lg text-sm cursor-pointer border ${
                    editorFilter === key
                      ? 'bg-amber-500 text-slate-950 border-amber-400 font-semibold'
                      : 'bg-slate-900 text-slate-300 border-slate-700 hover:bg-slate-800'
                  }`}
                >
                  {label}
                </button>
              ))}
            </div>

            {/* Dual Columns */}
            <div className="grid grid-cols-1 lg:grid-cols-2 gap-4">
              {/* Left: Active Deck */}
              <div className="p-4 rounded-xl bg-slate-900/80 border border-slate-800 flex flex-col gap-2.5">
                <div className="font-semibold text-white">
                  【出战卡组（{run.masterDeck.length} 张）】点击卡牌 → 移回背包
                </div>
                <div className="flex flex-col gap-1.5 max-h-[420px] overflow-y-auto pr-1">
                  {run.masterDeck
                    .filter((c) => cardMatchesFilter(c, editorFilter))
                    .map((c) => (
                      <button
                        key={c.uid}
                        onClick={() =>
                          setRun((prev) => ({
                            ...prev,
                            masterDeck: prev.masterDeck.filter((item) => item.uid !== c.uid),
                            cardInventory: [...prev.cardInventory, c],
                          }))
                        }
                        className="text-left px-3 py-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-sm text-slate-100 cursor-pointer flex items-center justify-between gap-2"
                      >
                        <span>
                          <span className="text-sky-300">[{getCardOwnerLabel(c)}]</span> {c.cardName} · 费:{c.cost}{' '}
                          <span className="text-slate-400">{formatCardDesc(c)}</span>
                        </span>
                        <span className="text-xs text-slate-400 shrink-0">→ 背包</span>
                      </button>
                    ))}
                  {run.masterDeck.filter((c) => cardMatchesFilter(c, editorFilter)).length === 0 && (
                    <div className="text-sm text-slate-400 py-4 text-center">（当前筛选下出战卡组为空）</div>
                  )}
                </div>
              </div>

              {/* Right: Inventory */}
              <div className="p-4 rounded-xl bg-slate-900/80 border border-slate-800 flex flex-col gap-2.5">
                <div className="font-semibold text-white">
                  【卡牌背包（{run.cardInventory.length} 张）】点击卡牌 ← 编入出战
                </div>
                <div className="flex flex-col gap-1.5 max-h-[420px] overflow-y-auto pr-1">
                  {run.cardInventory
                    .filter((c) => cardMatchesFilter(c, editorFilter))
                    .map((c) => (
                      <button
                        key={c.uid}
                        onClick={() =>
                          setRun((prev) => ({
                            ...prev,
                            cardInventory: prev.cardInventory.filter((item) => item.uid !== c.uid),
                            masterDeck: [...prev.masterDeck, c],
                          }))
                        }
                        className="text-left px-3 py-2 rounded-lg bg-slate-800 hover:bg-slate-700 border border-slate-700 text-sm text-slate-100 cursor-pointer flex items-center justify-between gap-2"
                      >
                        <span className="text-xs text-emerald-300 shrink-0">← 出战</span>
                        <span className="flex-1">
                          <span className="text-sky-300">[{getCardOwnerLabel(c)}]</span> {c.cardName} · 费:{c.cost}{' '}
                          <span className="text-slate-400">{formatCardDesc(c)}</span>
                        </span>
                      </button>
                    ))}
                  {run.cardInventory.filter((c) => cardMatchesFilter(c, editorFilter)).length === 0 && (
                    <div className="text-sm text-slate-400 py-4 text-center">
                      （当前筛选下背包为空；战后掉落与商店买包的新卡会自动进入此处）
                    </div>
                  )}
                </div>
              </div>
            </div>

            <div className="flex flex-wrap gap-3">
              <button
                disabled={deckValidation.incomplete.length === 0}
                onClick={() => {
                  setRun((prev) => {
                    const toKeep: CardData[] = [];
                    const toReturn: CardData[] = [];
                    for (const c of prev.masterDeck) {
                      const cnt = c.ownerMinionId ? getMinionCardCount(prev, c.ownerMinionId) : 99;
                      if (c.ownerMinionId && cnt > 0 && cnt < MIN_CARDS_PER_MINION) {
                        toReturn.push(c);
                      } else {
                        toKeep.push(c);
                      }
                    }
                    return {
                      ...prev,
                      masterDeck: toKeep,
                      cardInventory: [...prev.cardInventory, ...toReturn],
                    };
                  });
                }}
                className="px-4 py-2.5 rounded-lg bg-amber-600 hover:bg-amber-500 disabled:opacity-40 disabled:cursor-not-allowed text-white font-medium cursor-pointer"
              >
                一键撤回不足 {MIN_CARDS_PER_MINION} 张的爪牙卡
              </button>
              <button
                disabled={!deckValidation.ok}
                onClick={() => {
                  setRun((prev) => ({
                    ...prev,
                    lastNotice: `出战卡组已更新（${deckValidation.active.length} 名爪牙出战，共 ${prev.masterDeck.length} 张卡）。`,
                  }));
                  setScreen(editorReturnScreen);
                }}
                className="px-4 py-2.5 rounded-lg bg-emerald-600 hover:bg-emerald-500 disabled:opacity-40 disabled:cursor-not-allowed text-white font-medium cursor-pointer"
              >
                {editorReturnScreen === 'shop' ? '完成编辑，返回商店' : '完成编辑，返回地图'}
              </button>
            </div>
          </section>
        )}

        {/* ================= SCREEN 4: BATTLE ================= */}
        {screen === 'battle' && battle && (
          <section className="flex flex-col gap-4 flex-1">
            {/* Combatants Row */}
            <div className="grid grid-cols-1 lg:grid-cols-2 gap-4">
              {/* Allies */}
              <div className="p-4 rounded-xl bg-slate-900/85 border border-slate-800 flex flex-col gap-2.5">
                <div className="flex items-center justify-between border-b border-slate-800 pb-2">
                  <span className="font-semibold text-sky-300 flex items-center gap-1.5">
                    <Shield className="w-4 h-4" />
                    我方阵营
                  </span>
                  <span className="text-sm text-slate-200">
                    牌手 HP {run.playerHp}/{run.playerMaxHp} · 格挡 {battle.playerBlock}
                  </span>
                </div>
                <div className="flex flex-col gap-2">
                  {battle.minions.map((m) => (
                    <div
                      key={m.id}
                      className={`p-3 rounded-lg border text-sm ${
                        m.reviveCd > 0
                          ? 'bg-rose-950/25 border-rose-800/50 text-slate-400'
                          : 'bg-slate-950/60 border-slate-800 text-slate-100'
                      }`}
                    >
                      <div className="flex items-center justify-between">
                        <span className="font-semibold text-white">
                          {m.name}{' '}
                          <span className="text-xs font-normal text-slate-400">
                            ({m.reviveCd > 0 ? `复活倒计时 ${m.reviveCd}` : '存活'})
                          </span>
                        </span>
                        <span className="text-xs px-2 py-0.5 rounded bg-amber-500/15 text-amber-300">
                          情感 Lv.{m.emotion.level} (绿{m.emotion.greenPoints}/红{m.emotion.redPoints})
                        </span>
                      </div>
                      <div className="mt-1 text-xs text-slate-300 flex flex-wrap gap-x-3 gap-y-1">
                        <span>HP {m.hp}/{m.maxHp}</span>
                        <span>格挡 {m.block}</span>
                        <span>力量 {m.strength}</span>
                        <span>防长 +{m.defGrowth}</span>
                        {m.burn > 0 && <span className="text-orange-400">🔥 燃烧 {m.burn}</span>}
                      </div>
                    </div>
                  ))}
                </div>
              </div>

              {/* Enemy */}
              <div className="p-4 rounded-xl bg-slate-900/85 border border-rose-900/50 flex flex-col gap-2.5">
                <div className="flex items-center justify-between border-b border-slate-800 pb-2">
                  <span className="font-semibold text-rose-300">{battle.enemyName}</span>
                  <span className="text-sm font-semibold text-white">
                    HP {battle.enemyHp}/{battle.enemyMaxHp} · 格挡 {battle.enemyBlock}
                  </span>
                </div>
                <div className="w-full h-2.5 rounded-full bg-slate-800 overflow-hidden">
                  <div
                    className="h-full bg-rose-500 transition-all duration-300"
                    style={{ width: `${Math.max(0, (battle.enemyHp / battle.enemyMaxHp) * 100)}%` }}
                  />
                </div>
                <div className="flex flex-col gap-1.5 text-sm">
                  <div className="text-xs uppercase tracking-wider text-slate-400">敌方拼点槽</div>
                  {battle.enemySlots.length === 0 ? (
                    <div className="text-xs text-emerald-300 px-2.5 py-2 rounded bg-emerald-950/30 border border-emerald-800/40">
                      敌方拼点槽已清空！继续出牌将直接单方面命中！
                    </div>
                  ) : (
                    battle.enemySlots.map((slot, idx) => (
                      <div
                        key={slot.uid}
                        className={`px-3 py-2 rounded-lg border flex items-center justify-between ${
                          idx === battle.enemySlotPointer
                            ? 'bg-rose-950/40 border-rose-500/70 text-white'
                            : 'bg-slate-950/50 border-slate-800 text-slate-300'
                        }`}
                      >
                        <span>
                          {idx === battle.enemySlotPointer ? '▶ ' : ''}
                          [{idx + 1}] {slot.cardName}
                        </span>
                        <span className="text-xs text-amber-300">{formatCardDesc(slot)}</span>
                      </div>
                    ))
                  )}
                </div>
                {battle.enemyIntent && (
                  <div className="text-xs text-yellow-300 px-3 py-2 rounded-lg bg-yellow-950/25 border border-yellow-800/40">
                    {getEnemyIntentSummary(battle.enemyIntent)}
                  </div>
                )}
              </div>
            </div>

            {/* Battle Log */}
            <div className="p-3.5 rounded-xl bg-slate-950/80 border border-slate-800 h-44 overflow-y-auto flex flex-col gap-1 font-mono text-xs">
              {battle.logs.map((entry) => (
                <div key={entry.id} className={LOG_TONE_CLASS[entry.tone]}>
                  {entry.text}
                </div>
              ))}
            </div>

            {/* Turn Controls */}
            <div className="flex flex-wrap items-center justify-between gap-3 px-4 py-3 rounded-xl bg-slate-900/90 border border-slate-800">
              <div className="flex flex-wrap items-center gap-4 text-sm">
                <span className="font-bold text-amber-300">费用：{battle.deck.currentEnergy}</span>
                <span className="text-slate-300">抽牌堆：{battle.deck.drawPile.length}</span>
                <span className="text-slate-300">弃牌堆：{battle.deck.discardPile.length}</span>
                <span className="text-slate-300">回合：{battle.deck.turnNumber}</span>
              </div>

              {!battle.finished ? (
                <button
                  onClick={handleEndPlayerTurn}
                  className="px-4 py-2 rounded-lg bg-amber-500 hover:bg-amber-400 text-slate-950 font-semibold cursor-pointer"
                >
                  结束回合（自动保留前 2 张）
                </button>
              ) : (
                <button
                  onClick={handleFinishBattleAndExit}
                  className="px-4 py-2 rounded-lg bg-emerald-500 hover:bg-emerald-400 text-slate-950 font-semibold cursor-pointer"
                >
                  {battle.enemyHp <= 0 ? '领取奖励并返回地图' : '重新开始 Demo'}
                </button>
              )}
            </div>

            {/* Hand Cards */}
            <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-5 gap-3">
              {battle.deck.hand.map((card, i) => {
                const deadIds = battle.minions.filter((m) => m.reviveCd > 0).map((m) => m.id);
                const check = canPlayCard(battle.deck, card, deadIds);
                const disabled = battle.finished || !check.ok;
                return (
                  <button
                    key={`${card.uid}_${i}`}
                    disabled={disabled}
                    onClick={() => handlePlayBattleCard(i)}
                    title={check.reason || formatCardDesc(card)}
                    className={`text-left p-3.5 rounded-xl border transition flex flex-col gap-2 ${
                      disabled
                        ? 'opacity-40 cursor-not-allowed bg-slate-950/60 border-slate-800'
                        : 'bg-slate-900 hover:bg-slate-800 border-slate-700 hover:border-amber-400 cursor-pointer'
                    }`}
                  >
                    <div className="flex items-start justify-between gap-1.5">
                      <span className="font-semibold text-sm text-white leading-snug">
                        {card.cardName}
                      </span>
                      <span className="px-1.5 py-0.5 rounded bg-sky-500/20 text-sky-300 text-xs font-bold shrink-0">
                        {card.cost}费
                      </span>
                    </div>
                    <div className="text-[11px] text-slate-400">[{getCardOwnerLabel(card)}]</div>
                    <div className="text-xs text-amber-200/90 mt-auto">{formatCardDesc(card)}</div>
                  </button>
                );
              })}
            </div>
          </section>
        )}
      </main>

      {/* Footer Note */}
      <footer className="px-5 py-2.5 border-t border-slate-800/60 text-xs text-slate-500 flex items-center justify-between">
        <span className="inline-flex items-center gap-1.5">
          <MapIcon className="w-3.5 h-3.5" />
          原始 Godot 4.5 脚本仍保留于 /tsg 目录；当前运行的是对应核心逻辑的 Web 预览版
        </span>
      </footer>
    </div>
  );
}
