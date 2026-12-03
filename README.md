# GSA for Multi Theft Auto

Mobile Mapping Systems game adapted from original [GSA](https://github.com/kauevestena/gsa). The primary loop is mobile acquisition, processing, product QC, delivery and fleet progression. The existing portable RTK training is supporting infrastructure. See the proposed [MMS direction](https://github.com/kauevestena/gsa-spec/pull/2).

Initial scientific foundation for [GSA specification 0.1.0](https://github.com/kauevestena/gsa-spec/tree/5a3f646dd489666b2a5487926e3a649dde3ef373). This repository contains original Lua code and shared JSON content only. MTA and a compatible, legally obtained GTA San Andreas installation are supplied separately. No proprietary assets are distributed.

## Layout

- resources/gsa/core: pure Lua 5.1-compatible services, used by the headless runner and MTA server.
- resources/gsa/server: MTA integration boundary, resource startup and position diagnostic.
- resources/gsa/client: client entry point (presentation only).
- tests: deterministic adapter, including file-backed save/reload.
- tools: pinned-spec verification and result generation.

## Numerical conformance

```sh
git clone https://github.com/kauevestena/gsa-spec.git ../gsa-spec
git -C ../gsa-spec checkout 5a3f646dd489666b2a5487926e3a649dde3ef373
python3 -m pip install -r ../gsa-spec/requirements.txt
python3 tools/conformance.py --spec ../gsa-spec --lua lua5.1 --output results.json
```

The driver checks the spec commit, invokes the original spec checker, runs the actual Lua services and checks their output using the same checker. Expected results never enter the Lua runner. Runtime identifies the headless Lua interpreter, not an MTA build. CI runs on Lua 5.1 and 5.4.

## MTA smoke test (manual; not yet executed)

Copy resources/gsa into the server's mods/deathmatch/resources directory; in the server console run refresh and start gsa. Connect with a compatible MTA client. Verify resource startup without script errors and use /gsaenu in chat to report the player's current ENU and distinct orthometric height. MTA local XYZ maps to east/north/up at one unit per metre, with datum origin removed before engine conversion. Engine float precision, map mapping and streaming remain to be validated in an actual client.

This is **not a playable mission yet**. The core accepts semantic observations, but actual safe-zone/sunlight/sky observations, player interactions, hazard actors, paused simulation clock, server session ownership, production acquisition, persistence integration and UI are subsequent work. The fixture synthesizes observations outside the estimator and exercises the same pure services, including save encoding and decoding. No carrier-phase solver or real GNSS is claimed.

## Next playable gate

First implement a mobile facade contract: select a camera platform, capture multiple views along a route, reconstruct features using measured image rays and estimated poses, inspect QC, recollect and deliver once. The camera kernel is an initial headless increment, not a playable contract. The original 0.1.0 fixtures remain pinned and unchanged. Portable control training remains supported but is not the main campaign.

Run `lua5.1 tests/camera.lua resources/gsa` (also Lua 5.4) for independent local camera tests. These tests are not yet a versioned shared MMS fixture suite. Actual MTA camera acquisition, image quality, privacy, contract persistence and engine smoke tests remain outstanding.
