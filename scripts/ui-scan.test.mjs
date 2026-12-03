// The UI kit contract (scripts/ui-scan.mjs): each rule on a small fixture, then the real kit, its Theme and the
// screens built on it must be clean (every colour, font and size from Theme). `pnpm run check` also runs the
// kit-scope scan itself (`pnpm run ui:check`).
import assert from 'node:assert/strict';
import test from 'node:test';
import { scanSources, scanTree } from './ui-scan.mjs';

const project = {
  tree: {
    ReplicatedStorage: { $path: 'src/shared', Packages: { $path: 'Packages' } },
    StarterPlayer: { StarterPlayerScripts: { $path: 'src/client' } },
  },
};
const header = 'local ReplicatedStorage = game:GetService("ReplicatedStorage")\n';
const base = {
  'Packages/Trove.lua': '',
  'src/client/UI/init.luau': 'local Button = require(script.Components.Button)\nreturn { Button = Button }\n',
  'src/client/UI/Theme.luau': 'return { Name = "Gumdrop", Ink = Color3.fromHex("4a2a1c"), Gap = 12 }\n',
  'src/client/UI/Types.luau': 'return {}\n',
  'src/client/UI/Primitives.luau': 'local Theme = require(script.Parent.Theme)\nreturn function() return Instance.new("Frame") end\n',
  'src/client/UI/Components/Button.luau': `${header}local Trove = require(ReplicatedStorage.Packages.Trove)\nlocal Primitives = require(script.Parent.Parent.Primitives)\nreturn {}\n`,
};
const rules = (extra) => {
  const { findings, kitScope } = scanSources({ ...base, ...extra }, project);
  return { rules: findings.map((f) => `${f.path}:${f.rule}`), kitScope };
};

test('a clean fixture kit has no findings', () => {
  assert.deepEqual(rules({}).rules, []);
});

test('colours, fonts, asset ids and timings belong in Theme', () => {
  const found = rules({
    'src/client/UI/Components/Bad.luau': [
      'local a = Color3.fromRGB(255, 0, 0)',
      'local b = Font.new("rbxasset://fonts/families/FredokaOne.json")',
      'local c = "rbxassetid://123"',
      'local d = TweenInfo.new(0.2)',
      'local label = {}',
      'label.TextSize = 24',
    ].join('\n\n'),
  }).rules;
  assert.equal(found.filter((r) => r === 'src/client/UI/Components/Bad.luau:ui-values').length, 5);
});

test('components never use literal pixel sizes or TextScaled', () => {
  const found = rules({
    'src/client/UI/Components/Bad.luau': 'local a = UDim2.new(1, -24, 0, 8)\n\nlocal b = UDim2.fromOffset(40, 40)\n\nlocal c = UDim2.fromScale(1, 1)\n\nlabel.TextScaled = true\n',
  }).rules;
  assert.equal(found.filter((r) => r.endsWith(':ui-metrics')).length, 3);
});

test('only Primitives builds GUI', () => {
  assert.deepEqual(rules({ 'src/client/UI/Components/Bad.luau': 'local f = Instance.new("TextLabel")\n' }).rules, ['src/client/UI/Components/Bad.luau:ui-construction']);
  assert.deepEqual(rules({ 'src/client/Controllers/Screen.luau': 'local f = Instance.new("Frame")\n' }).rules, ['src/client/Controllers/Screen.luau:ui-construction']);
  assert.deepEqual(rules({ 'src/client/Controllers/World.luau': 'local f = Instance.new("Part")\n' }).rules, []);
});

test('screens use the facade only, and never style or lay out GUI themselves', () => {
  const { rules: found, kitScope } = rules({
    'src/client/Controllers/Screen.luau': [
      'local UI = require(script.Parent.Parent:WaitForChild("UI"))',
      'local Primitives = require(script.Parent.Parent.UI.Primitives)',
      'local frame = {}',
      'frame.BackgroundColor3 = UI.Theme.Colour.Ink',
      'frame.Position = UDim2.fromOffset(4, 4)',
    ].join('\n'),
  });
  assert.deepEqual(found.sort(), ['src/client/Controllers/Screen.luau:ui-internals', 'src/client/Controllers/Screen.luau:ui-values', 'src/client/Controllers/Screen.luau:ui-values']);
  assert.ok(kitScope.has('src/client/Controllers/Screen.luau'), 'a screen requiring the facade is in kit scope');
});

test('client controllers and screens never hold a constant colour, kit scope or not', () => {
  const found = rules({
    'src/client/Controllers/World.luau': [
      'local a = Color3.fromRGB(120, 230, 150)',
      'local b = ColorSequence.new(Color3.fromRGB(255, 214, 64))',
      'local c = Color3.new(0.1, -0.07, 0.06)',
      'local d = Color3.fromHex("ffffff")',
      'local e = BrickColor.new("Bright red")',
    ].join('\n\n'),
    'src/client/Controllers/Data.luau': 'local spec = {}\nlocal a = Color3.fromRGB(spec.Body[1], spec.Body[2], spec.Body[3])\nlocal b = ColorSequence.new(spec.Colour)\n',
    'src/shared/Config/Colours.luau': 'return { Body = Color3.fromRGB(1, 2, 3) }\n',
  }).rules;
  assert.equal(found.filter((r) => r === 'src/client/Controllers/World.luau:ui-colour').length, 5);
  assert.deepEqual(found.filter((r) => !r.startsWith('src/client/Controllers/World.luau')), []);
});

test('kit imports only go down the layers, without cycles or dynamic requires', () => {
  // Theme -> Primitives goes up a layer, and closes a cycle with Primitives -> Theme (reported on both ends).
  const upward = rules({ 'src/client/UI/Theme.luau': 'local P = require(script.Parent.Primitives)\nreturn { Name = "x" }\n' }).rules;
  assert.deepEqual([...new Set(upward)].sort(), ['src/client/UI/Primitives.luau:ui-layer-graph', 'src/client/UI/Theme.luau:ui-layer-graph']);
  assert.deepEqual(rules({ 'src/client/UI/Components/Bad.luau': 'local name = "Theme"\nlocal x = require(script.Parent.Parent[name])\n' }).rules, ['src/client/UI/Components/Bad.luau:ui-layer-graph']);
});

test('one Theme, tweened only by Motion', () => {
  assert.deepEqual(rules({ 'src/client/UI/Theme.luau': 'return { Themes = {}, Name = "x" }\n' }).rules, ['src/client/UI/Theme.luau:ui-theme']);
  const tween = 'local TweenService = game:GetService("TweenService")\nTweenService:Create(a, b, c)\n';
  assert.deepEqual(rules({ 'src/client/UI/Components/Bad.luau': tween }).rules, ['src/client/UI/Components/Bad.luau:ui-motion']);
  assert.deepEqual(rules({ 'src/client/UI/Motion.luau': tween }).rules, []);
});

test('the real kit, its Theme and the screens built on it follow the contract', () => {
  const { findings, kitScope } = scanTree('.');
  assert.ok(kitScope.has('src/client/UI/Theme.luau'), 'Theme found');
  assert.ok(kitScope.has('src/client/Controllers/UIController/Screens/Hud.luau'), 'the main menu is built on the kit');
  const kit = findings.filter((f) => kitScope.has(f.path) || f.rule === 'ui-colour');
  assert.deepEqual(kit.map((f) => `${f.path}:${f.line}:${f.rule}: ${f.message}`), []);
});
