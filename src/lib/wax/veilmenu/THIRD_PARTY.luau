--!strict
--[[
Third-party code in Veil Menu.

Infinite Yield 6.5 (https://github.com/EdgeIY/infiniteyield). Adapted from it:
  movement: fly (Infinite Yield style), speed (TP Walk), swim, edgejump, follow (walk to, orbit, head sit, stare)
  player: fling (spin and walk), character (hip height, slope, no sit, freeze animations, refresh), antikick,
          joinlogs, server (server hop, auto rejoin)
  render: partesp, hovernames, camera (shift lock, see through walls, sensitivity)
  world: clickdelete, invisibleparts, interact (fire prompts and click detectors)
  combat: reach
  utility: chatlogs, sounds, tools

MIT License

Copyright (c) 2026 EdgeIY

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
--------------------------------------------------------------------------------------------------------------
Game objects and techniques learned from open-source scripts (no code copied; each module is written for Veil):
  Null-Fire by InfernusScripts (github.com/InfernusScripts/Null-Fire): NDS teleports, anti earthquake, blizzard and
    sandstorm screens, part network ownership; Dead Rails and Hide or Die objects and remotes.
  mspaint (github.com/VapeVoidware/VW-Add): Doors anti Screech/Halt/Eyes/Snare, door reach, library code, Seek.
  xDTaraZ's Murder Mystery 2 script (github.com/xDTaraZz/Roblox-Scripts): MM2 roles roster, gun and knife remotes,
    coin bag events.
  fare5a's Blade Ball script (github.com/fare5a/script-hub): the ball's attributes and parrying through the block
    button.
]]
return nil
