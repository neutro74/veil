// The instance classes the sample explorer knows: their icon, their properties (grouped into categories the way
// Properties shows them) and their defaults for Insert Object. Values: bool, number, int, string, enum (a name
// from ENUMS), vector3 [x, y, z], color3 [r, g, b] 0-255, ref (another instance's id or null).
import { Globe, Camera, Mountain, Box, Boxes, FileCode2, FileCog, FileTerminal, Music, Lightbulb, Monitor, Type, Folder, Users, User, Sun, Cloud, Database, Server, PersonStanding, Radio, MapPin, Shapes } from '@lucide/svelte';

export const ENUMS = {
  Material: ['Plastic', 'SmoothPlastic', 'Neon', 'Wood', 'WoodPlanks', 'Metal', 'DiamondPlate', 'Glass', 'Concrete', 'Brick', 'Cobblestone', 'Granite', 'Marble', 'Slate', 'Grass', 'Sand', 'Ice', 'Fabric', 'ForceField'],
  PartType: ['Block', 'Ball', 'Cylinder', 'Wedge', 'CornerWedge'],
  CameraType: ['Custom', 'Scriptable', 'Fixed', 'Follow', 'Track', 'Attach', 'Watch', 'Orbital'],
  NormalId: ['Front', 'Back', 'Top', 'Bottom', 'Left', 'Right'],
  RunContext: ['Legacy', 'Server', 'Client', 'Plugin'],
  Font: ['SourceSans', 'Gotham', 'Arial', 'Code', 'Cartoon', 'Fantasy', 'Arcade', 'Ubuntu'],
  Technology: ['Voxel', 'ShadowMap', 'Future', 'Compatibility'],
  RollOffMode: ['Inverse', 'Linear', 'InverseTapered', 'LinearSquare'],
  TextXAlignment: ['Left', 'Center', 'Right'],
};

// The order categories are listed in.
export const CATEGORIES = ['Appearance', 'Data', 'Text', 'Behavior', 'Collision', 'Part', 'Transform', 'Physics', 'Light', 'Playback', 'Emitter', 'Water', 'Fog', 'Camera', 'Character', 'Teams'];

const P = (name, type, cat, def, more = {}) => ({ name, type, cat, def, ...more });

const BASE_PART = [
  P('Color', 'color3', 'Appearance', [163, 162, 165]),
  P('Material', 'enum', 'Appearance', 'Plastic', { enum: 'Material' }),
  P('Reflectance', 'number', 'Appearance', 0, { min: 0, max: 1 }),
  P('Transparency', 'number', 'Appearance', 0, { min: 0, max: 1 }),
  P('CastShadow', 'bool', 'Appearance', true),
  P('Anchored', 'bool', 'Behavior', false),
  P('Locked', 'bool', 'Behavior', false),
  P('CanCollide', 'bool', 'Collision', true),
  P('CanQuery', 'bool', 'Collision', true),
  P('CanTouch', 'bool', 'Collision', true),
  P('Massless', 'bool', 'Part', false),
  P('Position', 'vector3', 'Transform', [0, 0.5, 0]),
  P('Orientation', 'vector3', 'Transform', [0, 0, 0]),
  P('Size', 'vector3', 'Transform', [4, 1, 2]),
];

export const CLASSES = {
  Instance: { props: [P('Archivable', 'bool', 'Data', true)] },
  Workspace: { base: 'Instance', icon: Globe, service: true, props: [P('Gravity', 'number', 'Physics', 196.2), P('FallenPartsDestroyHeight', 'number', 'Physics', -500), P('StreamingEnabled', 'bool', 'Behavior', false, { ro: true })] },
  Camera: { base: 'Instance', icon: Camera, locked: true, props: [P('FieldOfView', 'number', 'Data', 70, { min: 1, max: 120 }), P('CameraType', 'enum', 'Camera', 'Custom', { enum: 'CameraType' })] },
  Terrain: {
    base: 'Instance',
    icon: Mountain,
    locked: true,
    props: [P('WaterColor', 'color3', 'Water', [12, 84, 92]), P('WaterTransparency', 'number', 'Water', 0.3, { min: 0, max: 1 }), P('WaterWaveSize', 'number', 'Water', 0.15), P('Decoration', 'bool', 'Appearance', false)],
  },
  BasePart: { base: 'Instance', abstract: true, props: BASE_PART },
  Part: { base: 'BasePart', icon: Box, insertable: true, props: [P('Shape', 'enum', 'Part', 'Block', { enum: 'PartType' })] },
  SpawnLocation: {
    base: 'Part',
    icon: MapPin,
    insertable: true,
    props: [P('Enabled', 'bool', 'Behavior', true), P('Duration', 'int', 'Data', 10, { min: 0 }), P('Neutral', 'bool', 'Teams', true), P('AllowTeamChangeOnTouch', 'bool', 'Teams', false)],
  },
  Model: { base: 'Instance', icon: Boxes, insertable: true, props: [P('PrimaryPart', 'ref', 'Data', null, { refOf: 'BasePart' })] },
  Folder: { base: 'Instance', icon: Folder, insertable: true, props: [] },
  LuaSourceContainer: { base: 'Instance', abstract: true, script: true, props: [] },
  Script: {
    base: 'LuaSourceContainer',
    icon: FileCode2,
    insertable: true,
    source: 'print("Hello world!")\n',
    props: [P('Enabled', 'bool', 'Behavior', true), P('RunContext', 'enum', 'Behavior', 'Legacy', { enum: 'RunContext' })],
  },
  LocalScript: { base: 'LuaSourceContainer', icon: FileTerminal, insertable: true, source: 'print("Hello world!")\n', props: [P('Enabled', 'bool', 'Behavior', true)] },
  ModuleScript: { base: 'LuaSourceContainer', icon: FileCog, insertable: true, source: 'local module = {}\n\nreturn module\n', props: [] },
  Sound: {
    base: 'Instance',
    icon: Music,
    insertable: true,
    props: [
      P('SoundId', 'string', 'Data', ''),
      P('Volume', 'number', 'Playback', 0.5, { min: 0, max: 10 }),
      P('PlaybackSpeed', 'number', 'Playback', 1, { min: 0 }),
      P('Looped', 'bool', 'Playback', false),
      P('Playing', 'bool', 'Playback', false),
      P('RollOffMode', 'enum', 'Emitter', 'Inverse', { enum: 'RollOffMode' }),
      P('RollOffMaxDistance', 'number', 'Emitter', 10000, { min: 0 }),
    ],
  },
  PointLight: {
    base: 'Instance',
    icon: Lightbulb,
    insertable: true,
    props: [P('Brightness', 'number', 'Appearance', 1, { min: 0 }), P('Color', 'color3', 'Appearance', [255, 255, 255]), P('Range', 'number', 'Appearance', 8, { min: 0, max: 60 }), P('Shadows', 'bool', 'Appearance', false), P('Enabled', 'bool', 'Behavior', true)],
  },
  SurfaceGui: {
    base: 'Instance',
    icon: Monitor,
    insertable: true,
    props: [P('Enabled', 'bool', 'Data', true), P('Face', 'enum', 'Data', 'Front', { enum: 'NormalId' }), P('AlwaysOnTop', 'bool', 'Behavior', false), P('LightInfluence', 'number', 'Appearance', 1, { min: 0, max: 1 })],
  },
  TextLabel: {
    base: 'Instance',
    icon: Type,
    insertable: true,
    props: [
      P('BackgroundColor3', 'color3', 'Appearance', [255, 255, 255]),
      P('BackgroundTransparency', 'number', 'Appearance', 0, { min: 0, max: 1 }),
      P('Visible', 'bool', 'Data', true),
      P('Size', 'string', 'Data', '{0, 200},{0, 50}'),
      P('Text', 'string', 'Text', 'Label'),
      P('Font', 'enum', 'Text', 'SourceSans', { enum: 'Font' }),
      P('TextColor3', 'color3', 'Text', [27, 42, 53]),
      P('TextScaled', 'bool', 'Text', false),
      P('TextSize', 'number', 'Text', 14, { min: 1, max: 100 }),
      P('TextXAlignment', 'enum', 'Text', 'Center', { enum: 'TextXAlignment' }),
    ],
  },
  Players: { base: 'Instance', icon: Users, service: true, props: [P('MaxPlayers', 'int', 'Data', 12, { ro: true }), P('RespawnTime', 'number', 'Data', 5, { min: 0 }), P('CharacterAutoLoads', 'bool', 'Behavior', true)] },
  Player: { base: 'Instance', icon: User, locked: true, props: [P('DisplayName', 'string', 'Data', '', { ro: true }), P('UserId', 'int', 'Data', 0, { ro: true }), P('AccountAge', 'int', 'Data', 0, { ro: true })] },
  Lighting: {
    base: 'Instance',
    icon: Sun,
    service: true,
    props: [
      P('Ambient', 'color3', 'Appearance', [70, 70, 70]),
      P('Brightness', 'number', 'Appearance', 2, { min: 0, max: 10 }),
      P('GlobalShadows', 'bool', 'Appearance', true),
      P('Technology', 'enum', 'Appearance', 'Future', { enum: 'Technology' }),
      P('ClockTime', 'number', 'Data', 14.5, { min: 0, max: 24 }),
      P('FogColor', 'color3', 'Fog', [192, 192, 192]),
      P('FogEnd', 'number', 'Fog', 100000, { min: 0 }),
    ],
  },
  Sky: { base: 'Instance', icon: Cloud, insertable: true, props: [P('CelestialBodiesShown', 'bool', 'Appearance', true), P('StarCount', 'int', 'Appearance', 3000, { min: 0 }), P('SunAngularSize', 'number', 'Appearance', 21, { min: 0, max: 60 })] },
  ReplicatedStorage: { base: 'Instance', icon: Database, service: true, props: [] },
  RemoteEvent: { base: 'Instance', icon: Radio, insertable: true, props: [] },
  ServerScriptService: { base: 'Instance', icon: Server, service: true, props: [] },
  StarterPlayer: {
    base: 'Instance',
    icon: PersonStanding,
    service: true,
    props: [P('CharacterWalkSpeed', 'number', 'Character', 16, { min: 0 }), P('CharacterJumpPower', 'number', 'Character', 50, { min: 0 }), P('CameraMaxZoomDistance', 'number', 'Camera', 128, { min: 0.5 })],
  },
  StarterPlayerScripts: { base: 'Instance', icon: Folder, locked: true, props: [] },
};

// The class and its bases, nearest first.
export function chain(className) {
  const out = [];
  for (let c = className; c && CLASSES[c]; c = CLASSES[c].base) out.push(c);
  return out;
}
export const isA = (className, base) => chain(className).includes(base);
export const iconOf = (className) => CLASSES[className]?.icon ?? Shapes;
export const isScript = (className) => isA(className, 'LuaSourceContainer');
// Services, players, the camera and terrain can't be renamed, moved, duplicated or deleted.
export const isLocked = (className) => !!(CLASSES[className]?.service || CLASSES[className]?.locked);

// Every property the class has, base class properties after its own.
export function propsOf(className) {
  const seen = new Set();
  const out = [];
  for (const c of chain(className).reverse())
    for (const p of CLASSES[c].props)
      if (!seen.has(p.name)) {
        seen.add(p.name);
        out.push(p);
      }
  return out;
}

export function defaults(className) {
  return Object.fromEntries(propsOf(className).map((p) => [p.name, structuredClone(p.def)]));
}

export const INSERTABLE = Object.keys(CLASSES).filter((c) => CLASSES[c].insertable);
