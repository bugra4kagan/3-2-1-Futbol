import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';

// Node's test runner isolates files. Set the build constant before importing
// the catalog, which is assembled once at module initialization.
process.env.FUTBOL_IOS = 'true';
const engine = await import('../game/retentionEngine');
const { STORE_ITEMS } = await import('../game/storeCatalog');

test('iOS accepts only documented launch parameters and has no sample score path', () => {
  const src = fs.readFileSync('src/App.tsx', 'utf8');
  assert.doesNotMatch(src, /demo_victory|suppressDemoAutoRecord|autostart/);
  assert.deepEqual([...src.matchAll(/urlParams\.get\('([^']+)'\)/g)].map(m => m[1]),
    ['room', 'tournament', 'challenge']);
});

test('iOS keeps legacy benefits, inventory and the owned frame without selling them', () => {
  const initial = engine.createInitialProgression('existing');
  const owner = { ...initial, unlockedGiftIds: ['bundle_vip_adfree_frame', 'frame_gold'] };
  assert.equal(engine.hasUnlimitedEnergy(owner), true);
  assert.equal(engine.hasUnlimitedEnergy({ ...initial, adFree: true }), true);
  assert.equal(engine.hasUnlimitedEnergy(initial), false);
  const equipped = engine.equipStoreItem(owner, 'bundle_vip_adfree_frame');
  assert.equal(equipped.progression.equippedFrame, 'vip');
  assert.deepEqual(equipped.progression.unlockedGiftIds, owner.unlockedGiftIds);
  assert.equal(engine.equipStoreItem(initial, 'bundle_vip_adfree_frame').ok, false);
  assert.ok(STORE_ITEMS.every(i => !i.priceTry && !['vip_bundle','ad_free','coin_pack'].includes(i.type)));
  for (const id of ['store_ad_free', 'bundle_vip_adfree_frame', 'frame_gold']) {
    assert.equal(engine.purchaseStoreItem(owner, id, 'money').ok, false);
  }
});

test('iOS coin cosmetics and weekly league have the same rules for new accounts', () => {
  const item = STORE_ITEMS.find(i => i.id === 'frame_gold')!;
  assert.ok(item.costCoins > 0);
  for (const id of ['demo', 'player']) {
    const player = { ...engine.createInitialProgression(id), coins: item.costCoins + 11 };
    const result = engine.purchaseStoreItem(player, item.id, 'coins');
    assert.equal(result.ok, true);
    assert.equal(result.progression.coins, 11);
    assert.ok(result.progression.unlockedGiftIds.includes(item.id));
    const league = engine.buildWeeklyLeagueDivisionStandings(player, { id, name: id, avatar: '⚽', score: 0 });
    assert.ok(league.entries.some(e => e.isBot));
    assert.equal(league.entries.filter(e => e.isUser).length, 1);
  }
});

test('iOS App Check accepts only valid, unexpired native results', async () => {
  const { getIosAppCheckToken } = await import('../ios/appCheck');
  const valid = { token: 'fixture', expireTimeMillis: Date.now() + 60000 };
  const result = await getIosAppCheckToken('demo-futbol321', 'fixture-id', {
    async getFirebaseAppCheckToken(params) {
      assert.equal(params.projectId, 'demo-futbol321');
      assert.equal(params.iosAppId, 'fixture-id');
      return { ok: true, ...valid };
    },
  });
  assert.deepEqual(result, valid);
  for (const reply of [{ ok: false }, { ok: true }, { ok: true, ...valid, expireTimeMillis: 1 }]) {
    await assert.rejects(getIosAppCheckToken('demo-futbol321', undefined, {
      getFirebaseAppCheckToken: async () => reply,
    }), /token unavailable/);
  }
});
