# GSA for Multi Theft Auto

Mobile Mapping Systems game adapted from original [GSA](https://github.com/kauevestena/gsa). The primary loop is mobile acquisition, processing, product QC, delivery and fleet progression. The existing portable RTK training is supporting infrastructure. See the merged [MMS direction](https://github.com/kauevestena/gsa-spec/pull/2).

Initial scientific foundation for [GSA specification 0.1.0](https://github.com/kauevestena/gsa-spec/tree/5a3f646dd489666b2a5487926e3a649dde3ef373). This repository contains original Lua code and shared JSON content only. MTA and a compatible, legally obtained GTA San Andreas installation are supplied separately. No proprietary assets are distributed.

## Setup guide

A step-by-step installation and first-playtest tutorial for Windows and Debian-based Linux is in [docs/index.html](docs/index.html). It is a self-contained static page ready for GitHub Pages: in the repository settings choose **Pages → Deploy from a branch → `main` / `/docs`**.

## Layout

- resources/gsa/core: pure Lua 5.1-compatible services (control survey, camera kernel, facade contract, platform geometry, quality sampling, integrated navigation, mount calibration and LiDAR), used by the headless runner and MTA server.
- resources/gsa/server: MTA integration boundary, resource startup and position diagnostic.
- resources/gsa/client: client entry point (presentation only).
- tests: deterministic adapter, including file-backed save/reload.
- tools: pinned-spec verification and result generation. `tools/install-server-linux.sh [DIR]` installs or updates a local MTA Linux x64 server (official server, base configuration and default resources) with this resource enabled.

## Numerical conformance

The [original Blooper Album fixture](https://github.com/kauevestena/gsa-spec/blob/33e3fdad2a1bc8e9ef3c85b55e04f721f4246d74/specs/blooper-album.md) checks eleven prepared membership and replacement cases. The Lua kernel handles only IDs of already-masked thumbnails; it does not store images, mask pixels, issue rewards, or export anything.

The [original Gimbalina recovery fixture](https://github.com/kauevestena/gsa-spec/blob/ae459228f2c90344ae68d5d858d4612293832c7d/specs/gimbalina-recovery.md) compares 21 prepared stress, corn, retreat, and Office recovery steps. It does not place hazards, spend supplies, register a player command, or change live camera or campaign state.

```sh
git clone https://github.com/kauevestena/gsa-spec.git ../gsa-spec
git -C ../gsa-spec checkout "$(cat SPEC_REVISION)"
python3 -m pip install -r ../gsa-spec/requirements.txt
python3 tools/conformance.py --spec ../gsa-spec --lua lua5.1 --output results.json
```

The driver checks the spec commit and runs the actual Lua services against 13 control-survey fixtures (0.1.0), 17 shared camera cases (MMS Gate A, 0.2.0), nine facade replay probes (MMS Gate B, 0.3.0), and 22 HIST-01 progression probes across ordinary and calm (0.1.0), eight HIST-06 vertical accuracy cases (0.1.0), six HIST-06 coverage and recollection cases (0.1.0), seven HIST-06 protected-evidence and portal-stop cases (0.1.0), nine HIST-07 height-form cases (0.1.0), seven HIST-08 rain-filter reviews (0.1.0), five original-support HIST-01 image coverage cases (0.1.0), six HIST-01 reviewed-image fraction probes (0.1.0), three same-selection photographic reviews (0.1.0), and two HIST-01 synthetic thumbnail-mask passes (0.1.0). The shared checkers verify `results.json`, `camera-results.json`, `facade-results.json`, `progression-results.json`, `tunnel-vertical-results.json`, `tunnel-coverage-results.json`, `tunnel-custody-results.json`, `viaduct-height-results.json`, `rain-filter-results.json`, `story-image-results.json`, `story-image-fraction-results.json` `photographic-review-results.json` and `thumbnail-mask-results.json`. Use `--output`, `--camera-output`, `--facade-output`, `--progression-output`, `--tunnel-vertical-output`, `--tunnel-coverage-output`, `--tunnel-custody-output`, `--viaduct-height-output`, `--rain-filter-output`, `--story-image-output`, `--story-image-fraction-output` `--photographic-review-output` and `--thumbnail-mask-output` to select distinct destinations. CI archives the evidence per interpreter. Expected results stay outside the Lua runners.

The HIST-01 replay covers mission identity, failed and accepted deliveries, and settlement after serialization. It injects the story product QC outcome at the Lua service boundary. Playable Gate B and HIST-01 acceptance require separate MTA client runs.

The [original-support HIST-01 image replay](https://github.com/kauevestena/gsa-spec/blob/6fbb5e2198336466813d4c9c09a2033d005ec730/specs/hist-01-image-coverage-conformance.md) exercises an independent Lua evaluator for the original 80 cells / 20 required facade IDs. It consumes trusted photo-validity and projected IDs, not images, and does not check redaction, storage, reconstruction or approval. It is not loaded by the resource and leaves the current 20-cell synthetic story and Gate B training unchanged.

The separate [original HIST-01 reviewed-image fraction replay](https://github.com/kauevestena/gsa-spec/blob/b5b131043cde849015a3adbe936652ad8be3a462/specs/hist-01-review-image-conformance.md) uses unique selected protected photo IDs and precomputed capture validity. Explicit pruning can omit rejected photos only if at least one valid photo remains. It retains the original input and distinguishes no review from a reviewed failure. It does not score pixels, approve privacy masking, access storage, or change the live story.

The [HIST-01 photographic Office replay](https://github.com/kauevestena/gsa-spec/tree/b93282fa7a9f3343c54a3dbfad35d8cb1b87eb40/fixtures/hist-01-photographic-review/0.1.0) derives the reviewed-image fraction, coverage and missing facade IDs from one selection in a prepared protected fixture. It checks keeping both the original and recollected sets, and pruning rejected captures from the latter. It is test-only and does not run the live MTA story or training paths.

The [synthetic HIST-01 thumbnail-mask replay](https://github.com/kauevestena/gsa-spec/blob/b0a3983c4e05ca518992d9c3adabcffdf93c89b2/specs/hist-01-thumbnail-mask-conformance.md) starts after authorization and changes exactly thirteen legacy RGB8 pixels in a derivative on each pass. The driver independently checks adjacent pixels and hashes the packed source and derivative. It uses no personal images or captured mask flags, does not approve privacy compliance or delivery, and is not loaded by the MTA resource.

The HIST-06 vertical replay evaluates per-plate RMSE and relative height-difference RMSE from already-qualified independent vertical residuals. The coverage replay evaluates cell-count coverage, mean density, and recollection centers from preassigned point counts and clipped cell geometry. The protected-evidence replay takes already-inspected snapshots and distinguishes no office review from failed format or missing portal stops. These checks do not test point selection, positioning, acquisition, custody storage or reload, physical stop detection, native recollection guidance, or delivery. They do not add a playable tunnel mission.

The test-only [office binding witness](tests/tunnel_office_binding.lua) assembles the three checks from one protected snapshot. The same eligible slices supply synthetic, already-georeferenced points and distinct portal tags; a tag-bearing slice need not supply a point. The witness uses the original [tunnel footprint and check-plate locations](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Core/World/PortTunnelSurvey.cs#L16-L40) and [quality supports](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Missions/Quality/LidarCorridorQuality.cs#L15-L46) only to build a deterministic test for the [shared binding rule](https://github.com/kauevestena/gsa-spec/blob/0a3aa307f7102b15f23fc1462a79b86bfbc4e76e/specs/progression.md#bind-the-office-review-to-one-protected-evidence-view). It does not validate real cloud reconstruction or native map geometry.

The [HIST-07 height-form replay](https://github.com/kauevestena/gsa-spec/blob/12d16c54b0a090d1438a09254defabfc59b75f65/specs/hist-07-height-conformance.md) tests the three trusted form bindings and the two height fields separately. It keeps the expected orthometric heights private and checks each field against its own inclusive 0.02 m threshold without added rounding tolerance. It does not expose a form or test cloud geometry, storage, settlement or native playability.

The [HIST-07 underside panel replay](https://github.com/kauevestena/gsa-spec/blob/4a4758f543abdc74a37598dc9772fa4407f7d7a8/specs/hist-07-underside-cloud.md#prepared-panel-probes) reviews three prepared underdeck panels, with distinct absolute and relative evidence populations and exactly two adjacent height-difference pairs. This does not start a viaduct mission, grade the cloud grid, or settle a delivery.

The [HIST-07 prepared coverage replay](https://github.com/kauevestena/gsa-spec/blob/8d4143da01477474e1c6716236296cac812b3f41/specs/hist-07-underside-cloud.md#prepared-grid-probes) checks the original underneath rectangle, preserving separate minimum coverage and mean-density results. The full cloud and mission delivery are not started by this replay.

The prepared Viaduct Office replay checks coverage, mean density, absolute and relative panels, the separate h/H form, and the original batch-ID predicate together. A passing cloud cannot hide a swapped height entry, and correct heights cannot approve a sparse cloud. This consumes prepared Office evidence; it does not verify storage custody, launch the field route, pay Coords, or unlock Serra.

The [original Viaduct field-range reference](https://github.com/kauevestena/gsa-spec/blob/01b109f59a04616f0f823d87ccb7f63025e3fac5/specs/hist-07-viaduct-field-reference.md) now has an MTA numerical replay for the actual recording lane, the eleven stations, and the range-only pose estimate. It neither accepts tunnel stop tags nor selects an MTA map route. Prepared slice replay reconstructs measured returns using recorded ranges, the captured mount, and the original measurement identity; stale cached poses are ignored. The replay filters calibrated Viaduct slices from an already protected batch list supplied by a caller. It does not obtain storage receipts, capture player data or enable a live mission.

The [HIST-08 rain-filter replay](https://github.com/kauevestena/gsa-spec/blob/30ac81a95e12beb5214a12e755fbd67f6d022ab0/specs/hist-08-rain-filter-conformance.md) is a bounded Lua calculation on already-georeferenced samples, shared with the standalone rain practice. It preserves the raw upload, counts 3D support using all raw returns, applies the original binary32 intensity cutoff, and separately clips a synthetic box. It does not validate acquisition, real storage, mission geometry, acceptance, settlement or native play. The separate [full-size prepared Office fixture](https://github.com/kauevestena/gsa-spec/blob/94e529fcfa4f72a9ed1fea5ac54fa6435d471cf4/specs/hist-08-original-cumulative-office.md) compares partial and complete synthetic uploads using the original crop, density and panel rules. It only reads already-georeferenced protected evidence; it does not connect to live capture, custody, campaign progress or settlement.

## MTA server and client smoke tests

The resource loads and restarts on the Linux x86-64 MTA:SA 1.6 dedicated server. The server console can verify this through `restart gsa` and the `GSA mobile mapping training loaded.` startup message. The survey procedure below requires a compatible client.

For a **server-only, offline** clock smoke, run `python3 tools/smoke_native_clock.py /path/to/trusted-server.tar.gz --sha256 <expected-local-sha256> --scratch /path/to/writable-scratch`. Use an existing MTA:SA 1.6 Linux x86-64 server archive you trust; the supplied hash pins its bytes and is not a publisher signature. Requires Linux x86-64, Python 3, Git, `unshare`, and `/usr/bin/bwrap` with working user/PID/network namespaces. The tool loads the committed GSA resource and a temporary native clock probe, verifies command registration and the time boundaries, then shuts down and removes its scratch session. It does not connect a client, execute the player-only command, verify private chat, fetch software, or touch an existing server. Add `--harbor-preview` to load the committed Harbor asset kit and preview, verify the native command is registered, and check that the engine’s ground-contact API responds. This separate mode does not stream the deck, drive the van, or verify a survey stop.
 Add `--viaduct-spec /path/to/gsa-spec` with the shared checkout pinned to `37290f938c5739dbeb6516455595b16559c3914b` to also exercise native SQLite custody and Office review. It verifies 1,980 visible synthetic returns while the second batch remains pending, 2,000 after both are protected, and corrects the height form without changing the cloud. It does not exercise live capture, player account markers, payouts, or the game client.

Copy resources/gsa into the server's mods/deathmatch/resources directory (or on Linux run `tools/install-server-linux.sh`); in the server console run refresh and start gsa. Connect with a compatible MTA client. Verify resource startup without script errors and use /gsaenu in chat to report the player's current ENU and distinct orthometric height. MTA local XYZ maps to east/north/up at one unit per metre, with datum origin removed before engine conversion. Engine float precision, map mapping and streaming remain to be validated in an actual client.

The control-survey foundation is **not integrated into a playable RTK mission yet**. The core accepts semantic observations, but actual safe-zone/sunlight/sky observations, player interactions, hazard actors, paused simulation clock, server session ownership, production acquisition, persistence integration and UI are subsequent work. The fixture synthesizes observations outside the estimator and exercises the same pure services, including save encoding and decoding. No carrier-phase solver or real GNSS is claimed.

## HIST-01 campaign entry

Log in to an MTA account and run `/gsastory` to see the Commerce Street Facades offer. Dona Clara introduces City Hall's commission in private Office chat while the job is available, adapting the [shared campaign presentation](https://github.com/kauevestena/gsa-spec/blob/d9a604bc8be9d4dd2ef8d8fb1e5e885e51b6ea2f/specs/progression.md#L29) and [original Office greeting](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Missions/Campaign/Act1ClosureAndFullCampaignScripts.cs#L659-L662). Run `/gsastorystart [ordinary|calm]` to accept it independently of RTK and facade training. On foot at the west end of a clear, level area with at least 190 m of space to the east, run `/gsastorysite`. Capture there with `/gsastorycapture`, then move east 10 m for each successive capture. The north-facing camera models motion blur, framing and incidence from the server pose. `/gsastory` reports the next incomplete station and counts after reconnecting. `/gsastoryreset confirm` clears exposures while keeping the site. `/gsastorysite relocate` places a new site at your current position and discards exposures.

MTA's current story route uses one synthetic 2 m × 2 m support cell per facade (20 cells / 80 m² total), not the original world's 80 south-face cells. After a delivery rejection, the route names the first facade with no usable photo before suggesting a full-cell retake. Offsets are shown only in the survey's own interior and dimension. A successful new shutter also reports a framing demo: how many of four virtual 2 m columns project cleanly on an 8 m by 2 m face. Recentering at the station and stopping can improve this preview. It is not survey coverage, is not saved or replayed, and does not establish native or original-map parity.

The portable synthetic route preserves the original Old Center facade IDs and 10 m spacing. It puts one 2 m × 2 m support cell on each virtual facade 12 m north of the survey line. Its coverage denominator is 80 m². Captures use ideal geometry and the standard lens.

Run `/gsastoryredact` to mask the fictional sensitive patches in the current thumbnails, then submit with `/gsastorydeliver`. The server validates the internal image manifest and thumbnail contents against the saved captures. All 20 facades, at least 90% coverage and at least 80% usable images are required. Capture changes may require another privacy review. On acceptance, the story ledger records 400 Coords, 100 XP, 2 reputation and the HIST-02 unlock once.

The internal bundle contains synthetic thumbnails, with no GTA screen or player data. Real San Andreas facades, world occlusion and interactive MTA client validation are pending. The Lua tests exercise the route and durable transitions with simulated MTA account calls.

The first career offer explains the [original São Datum premise](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/specs/visao.md#objetivo): Elias uses surveys to challenge land grabbing and clandestine construction sustained by outdated maps. The introduction is informational; it does not accept a contract.

Read the [original Commerce Street dialogue](https://github.com/kauevestena/gsa-spec/blob/27203b7909239229b739f7b14f62b4d6f57eaa9e/fixtures/hist-01-original-voices/0.1.0/catalog.json) with `/gsastory hist-01 brief en` or `pt`. Three lines cover the commission, cart setup and independent checks. The last line appears only after approved delivery is saved; actual rework feedback still names the specific problem. Reading the briefing does not start or settle the job, write saves or reveal checkpoint locations.

Use `/gsastory hist-01 summary en` or `/gsastory hist-01 summary pt` for the [original Commerce Street title and summary](https://github.com/kauevestena/gsa-spec/blob/1ecbfd174659fb0dcddfa92ddd6108073e1217df/fixtures/hist-01-original-briefing/0.1.0/card.json). This reference does not start or deliver the survey. The existing `brief` command still shows dialogue with the original delivery gate.

Use `/gsastory hist-01 steps [en|pt]` for the [four original Commerce Street tutorial instructions](https://github.com/kauevestena/gsa-spec/blob/8b59399b71592bf644f859052533a265806a4441/fixtures/hist-01-original-tutorial-labels/0.1.0/steps.json). This is a read-only reference for field photos, office processing, conditional rework and approved delivery. Reading it does not start the survey, declare a QC issue, or grant payment.

## HIST-02 Lost storm drains

Use `/gsastory hist-02 brief en` or `pt` for the [original City Hall dialogue](https://github.com/kauevestena/gsa-spec/blob/ce6029dbe6cf89b38a48686592e7a643f8b880b0/fixtures/hist-02-original-voices/0.1.0/catalog.json). Previewing it does not accept the job. `/gsadraindeliver [en|pt]` adds Bia's original correction only if Office rejects image usability and the stored evidence includes rain blur. Arnaldo's outcome follows committed approval, not a preview or failed save. This changes no weather timing, quality rules, rewards, or vehicle ownership.

Use `/gsastory hist-02 summary en` or `/gsastory hist-02 summary pt` for the [original Lost Storm Drains title and summary](https://github.com/kauevestena/gsa-spec/blob/53e3d1c5d015ad2aa69d4a2e4c73af4224c4f376/fixtures/hist-02-original-briefing/0.1.0/card.json). After Commerce Street, this read-only reference is available without accepting the drainage job. It does not start the rain clock or grant a bicycle.

After delivering HIST-01, use `/gsastorystart hist-02 [ordinary|calm]`. Use `/gsadrainsite` on foot in a clear, level area with room to walk 2 m west and 167 m east. The synthetic route keeps the original 12 drain IDs and 15 m spacing. `/gsastory hist-02` shows the next west or east camera station. Use `/gsadraincapture` at each side to reconstruct a drain from two views.

New ordinary assignments use the original rain onset at three in-game hours of connected play. `/gsadrainclock` shows the saved clock, current mission rain, and the original due and expiry times (reference only). Each exposure keeps the rain conditions recorded when it was taken; reviewing or retaking it does not change older photos. This models rain blur for the assignment without changing the server sky. Ordinary assignments accepted before this update still use rain after the first two exposures. A failed shot stays in the usable-image denominator. Slow down, use `/gsadrainexposure short` and recollect. If delivery rejects image quality, it reports how many additional usable views are needed without more rejections, or warns when the existing log cannot fit enough retakes. It never clears captures automatically. Calm stays dry and uses the same acceptance rules. The teaching model uses a fixed GNSS bias and evaluates 3D residuals at separate check targets.

Use `/gsadrainredact` to mask the synthetic thumbnails and `/gsadraindeliver` to submit the inventory. Approval requires at least 11 distinct drains, at least 80% usable images, 3D RMSE at or below 2 m with at least three check points, and valid reviewed images. Accepted delivery adds 400 Coords, 100 XP and 2 reputation and records bicycle purchase eligibility and the HIST-03 unlock. Both story ledgers and survey logs are separate. `/gsadrainreset confirm` clears exposures and `/gsadrainsite relocate` replaces the survey site.

The route models synthetic observations and is covered by a simulated MTA account and movement walkthrough. True map geometry and native MTA client acceptance remain pending.

## Campaign vehicle shop

Use `/gsastoryshop` for the campaign balance and quotes. The balance includes the original 250-Coord starting amount, accepted story rewards and any purchase receipts. This calculation applies to existing saves and preserves recorded prices. Accepted HIST-02 delivery unlocks `/gsastorybuy bicycle`. With four reputation from the first two missions, the bicycle costs 398 Coords and leaves 652. Accepted HIST-03 delivery unlocks `/gsastorybuy scooter`. At six reputation the scooter costs 1,193 Coords and leaves 159 after both purchases. Ownership and the debits survive reconnects. Facade training uses its separate ledger.

After purchasing, stand outdoors on clear ground. Use `/gsastorybike` to deploy the bicycle or `/gsastoryscooter` to deploy the scooter two metres east. Deploying a vehicle recalls the previous one, and entering is restricted to its owner. Reconnect and deploy again without another charge. HIST-03 acquisition still requires the bicycle. Automated tests cover deployment and rider checks. A native client ride test is pending.

## HIST-03 Accessible sidewalk

Once HIST-03 is available, use `/gsastory hist-03 brief en` or `pt` to read the original dialogue by Bia, Dona Clara and Arnaldo. This read-only preview does not start the job or reveal checkpoint coordinates. Bia's delivery line appears only after the approved delivery has been saved; it unlocks the option to buy a scooter, not ownership. The [shared dialogue fixture](https://github.com/kauevestena/gsa-spec/blob/e732f4a384a8160c3b67a8519e2f4e164f04f797/fixtures/hist-03-original-voices/0.1.0/catalog.json) is pinned at SHA-256 `0f88d3a4471028473f951c1216189a5f3dd2e74b13249b0dfebe56e3f7aaf659`.

Use `/gsastory hist-03 summary en` or `/gsastory hist-03 summary pt` for the [original localized title and summary](https://github.com/kauevestena/gsa-spec/blob/f1c7d67b4b9235498ff4aacc979e3c57bfb5b811/fixtures/hist-03-original-briefing/0.1.0/card.json). This is a read-only reference, distinct from the voiced tutorial and the survey, purchase and settlement steps. The existing `brief` command still plays the dialogue when available.

After HIST-02 and the bicycle purchase, use `/gsastorystart hist-03 [ordinary|calm]`. Stand in a level area with room for two east–west passes and use `/gsasidewalksite`. The synthetic teaching route spans 2 m west to 198 m east of this point. Mount your campaign bicycle, use `/gsastory hist-03` to find the stations, and stop at each one for `/gsasidewalkcapture`. Capture both passes for all eight segments and their published controls. If `/gsasidewalkmeasure <1-8>` is missing a usable view, it points to that segment's next public camera station rather than the first unfinished segment. The [original University briefing](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/game/localization/en_US.po#L161-L171) and [shared handoff](https://github.com/kauevestena/gsa-spec/blob/2bc67c2f1f7b94f345b3a89b139a549588d1bc78/specs/progression.md#L76-L87) keep these passes and published controls separate from the independent QC references.

The model uses a level north-facing camera, known longitudinal planes and different synthetic GNSS offsets in the two passes. The published controls adjust those offsets. Separate checkpoint pairs evaluate horizontal width and signed curb-height differences. Use `/gsasidewalkmeasure 1` (or another segment, 1–8) after both usable passes to preview estimated clear width and curb height in metres. Values are provisional until both controls are captured; adjusted values still don't replace quality control. Use `/gsasidewalkredact` and `/gsasidewalkdeliver`. The survey requires eight segments, 80% usable survey images, reviewed thumbnails, a valid inventory and relative RMSE at or below 0.20 m. After rejection for an incomplete pair or a failed relative check with controls still missing, delivery points to the first usable capture still needed, from your current bike position (or on foot) in the survey world.

Accepted delivery adds 700 Coords, 125 XP and 2 reputation once and records scooter purchase eligibility and the HIST-04 unlock. `/gsasidewalkreset confirm` clears exposures. `/gsasidewalksite relocate` replaces the site. The command walkthrough uses simulated MTA account and vehicle calls. Actual street geometry and an interactive client ride are pending.

## HIST-04 Avenue Traffic Signs

Once HIST-04 is available, use `/gsastory hist-04 brief en` or `pt` for [the original City Hall dialogue](https://github.com/kauevestena/gsa-spec/blob/72038632c26c6b6d6deb0ebe5654f9cadc57287a/fixtures/hist-04-original-voices/0.1.0/catalog.json). This is read-only and does not reveal checkpoint coordinates. Arnaldo's final line appears only after an approved delivery is saved. It records car purchase eligibility without granting ownership or making Port and Waterfront playable here.

After HIST-03 and the scooter purchase, use `/gsastorystart hist-04 [ordinary|calm]`. The briefing names the original [Commerce Avenue commission and glare technique](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/game/localization/en_US.po#L644-L651); the actual MTA route remains synthetic. Arnaldo presents the commission, Dona Clara gives preparation context before a site is set, and Inspector Bia gives the review prompt. On foot in a clear, level area, use `/gsasignssite`. The portable synthetic route uses 18 m station spacing and extends from 3 m west to 237 m east of the chosen origin. Ride your campaign scooter. `/gsastory hist-04` points to the next west or east view and control station. Use `/gsasignscapture` to collect both views of each sign. If a near-head-on view is obscured by glare, capture feedback gives offsets from your scooter to that sign's published same-side station. Move there, stop and retake the image.

Observe both published corridor controls to adjust the synthetic camera scale error. Separate adjacent sign spacings are checked at delivery. The private active status points to spacing or glare rework before suggesting review and submission, using the same field checks as delivery. Use `/gsasignsredact` and `/gsasignsdeliver`. Delivery requires all 12 signs, at least 85% usable sign images, relative spacing RMSE at most 0.15 m, and a valid, reviewed inventory. `/gsasignsreset confirm` clears exposures. `/gsasignssite relocate` replaces the site.

Accepted delivery adds 900 Coords, 180 XP and 10 reputation once and records Act 1 completion, car purchase eligibility, and the Port and Waterfront unlocks. Delivering Act 1 makes the car offer visible in `/gsastoryshop`; the original 4,500-Coord price before discounts and 10 global reputation still apply. With sufficient career earnings, `/gsastorybuy car` records one purchase and `/gsastorycar` deploys the owned MTA wagon. Act 1 and the University commissions alone do not cover the car at its original price. Verified paid City Hall drainage receipts can close that gap; unlocking the offer does not grant ownership. In the scripted career example, after all ten University commissions, the car quote is 4,428 Coords and the balance is 4,059. Paying out City Hall offers **7** and **8** at 80% usable images adds 288 Coords each: the first leaves 81 to earn, and the second brings the balance to 4,635. You do not need the two six-drain offers in that example. Start with `/gsacitydrain offers` and check your own verified quote with `/gsastoryshop`; final credit, receipts already paid, and your current balance may differ. This is a server-scripted example, not a live client playthrough. Sector travel, panoramic car survey, actual map geometry and a native MTA client ride remain pending.

## São Datum survey landmarks (catalog only)

Use `/gsalandmarks old-center`, `port`, `waterfront` or `serra` for the eight original survey landmark names in English and Portuguese. Old Center also includes the original historical context about local position and height references. The catalog places no landmarks, records no visits or occupations, assigns no control points and grants no Coords or progression. See [shared landmark lore](https://github.com/kauevestena/gsa-spec/blob/a63717971e4c4aa8ea1b5648b00cfddab45c3d1d/specs/gameplay.md#old-center-survey-landmarks).

Use `/gsaprojection <card> [en|pt]` to read the original projection cards. For example, `/gsaprojection utm pt` shows the Portuguese title, application and distortion. Try `/gsaprojection` for all six names. This is reference text only: it does not collect a card, change the survey frame, grant rewards, or advance the campaign. The [pinned claim reference](https://github.com/kauevestena/gsa-spec/blob/b5646714c0afbfa241f876b4a36e8feec60708fd/specs/projection-card-unlocks.md) is checked in a separate server-side kernel for eligible pickups and save recovery. The catalog never calls it, and no live pickup or player-save integration is enabled.

Append `article`, for example `/gsaprojection utm en article`, to read the [original Geopédia text](https://github.com/kauevestena/gsa-spec/blob/53f8e616c30208894c537afd7cfc7133be42e649/fixtures/geopedia-collectible-reading/0.1.0/catalog.json). The ordinary command keeps its curated card text; neither view grants a card.

Use `/gsageopedia frame`, `/gsageopedia heights pt`, `/gsageopedia checks`, `/gsageopedia coverage`, or `/gsageopedia overlap` for the fictional local frame, a two-point height example, independent checks, provisional versus official photo coverage, or how speed affects consecutive overlap.

Use `/gsageopedia parallax en` to compare single, repeated, and separated camera views; `/gsageopedia relative en` for horizontal sidewalk width and signed curb height; or `/gsageopedia timing en` to compare a late camera pose with a bad mounting offset at two speeds. See the [shared survey reference](https://github.com/kauevestena/gsa-spec/blob/aa1e2a3e37b2c2d6abb8bbc633ce85da859bf2a0/specs/geopedia-survey-reference.md).

Use `/gsageopedia timing-note en` or `pt` to read the [original bilingual Geopédia article](https://github.com/kauevestena/gsa-spec/blob/a44aa26e330d5090b0a3e291a6d861ad05a7655a/specs/geopedia-survey-reference.md#time-synchronization--sincronização-temporal). It is separate from the existing two-speed exercise and does not calibrate equipment or change progress.

Use `/gsageopedia mentors en` or `pt` to read the [three original campaign mentor lines](https://github.com/kauevestena/gsa-spec/blob/aae5800592fcef0e177ef2c4913d257b55d716ca/specs/gameplay.md#campaign-voices), from Dona Clara, Arnaldo and Inspector Bia. This archive does not accept a contract, run calibration or disclose checkpoints.

Use `/gsageopedia rack-history en` or `pt` for the [original rack move example](https://github.com/kauevestena/gsa-spec/blob/c26dfd37a378e07adbd4a8c69e06caa20196fc5f/specs/mount-revision-reference.md). Compare why the 12 s capture keeps its original mount revision and why the 0.60 m stale-mount discrepancy is not a survey RMSE. These are prepared values; it does not inspect live equipment or change calibration.

For city lore, `/gsageopedia factions en` lists the five original fictional factions and distinguishes the neighborhood association. `/gsageopedia radio en` shows Professor Helena’s three Geodesy FM explanations; it does not play audio. Use `pt` for Portuguese on any page. The notes do not reveal mission checkpoints, start a survey, or change progress. See the [shared São Datum reference](https://github.com/kauevestena/gsa-spec/blob/aa1e2a3e37b2c2d6abb8bbc633ce85da859bf2a0/specs/gameplay.md#campaign-voices). The five names and their order are checked against the [shared bilingual catalog](https://github.com/kauevestena/gsa-spec/blob/2692a4e1ff13c31e7a83dafc731d33742b3cb0d3/fixtures/sao-datum-faction-catalog/0.1.0/catalog.json).

Use `/gsageopedia parkphoto en` or `pt` for the [original insurer’s optional Central Park photography reference](https://github.com/kauevestena/gsa-spec/blob/e6f5949903aa96c2b0dcf91febdf006e5fbd31f6/specs/proc-parque-offers.md). Even high area coverage cannot replace a missing assigned bench. This is not the existing sprint, a live MTA offer, or a reward.

The corresponding prepared photo review checks the exact benches selected by each offer and lists failures separately for coverage, usable photos, privacy and format. The four original samples can be replayed in Lua CI; this does not start or pay a contract.

Try `/gsaparkworksheet 0` to see the assigned benches, then enter `/gsaparkworksheet 0 99 100 yes yes 01,02,03` to check example evidence. It identifies the missing bench even at 99% area coverage. Prefix the arguments with `pt` for Portuguese. The worksheet reviews the values you enter; it does not take photos, start a job or pay Coords.

Use `/gsaparkworksheet clock 22:00` (or `/gsaparkworksheet pt clock 22:00`) to compare the original city board and the standalone generator across midnight. These are game-time examples, not your actual deadline.

For drainage and sidewalk inventories, try `/gsaofferclock sidewalk-b 22:00` or `/gsaofferclock pt drain-east 22:00`. The [original examples](https://github.com/kauevestena/gsa-spec/blob/d973a13ed9e8b4044d5684bffcfb68b8fc4dac0a/fixtures/proc-inventory-clocks/0.1.0/cases.json) separate the city-board deadlines from the standalone generator and keep the extra seconds on sidewalk loop B. The comparison never changes an active deadline or accepts an offer.

Try `/gsasignworksheet 0` for the [original optional traffic-sign inventory](https://github.com/kauevestena/gsa-spec/blob/7c44f332e15b8a3ed93fb13f528b240569b0efb8/specs/proc-placas-offers.md) or `/gsasignworksheet 0 0.15 80 yes yes 02,04,05` to check reported practice evidence. The worksheet keeps the west/east platform distinction, and a low relative RMSE does not excuse a missing sign. Add `pt` before the seed for Portuguese. No job starts and no Coords are paid.

Try `/gsafacadeworksheet 0` for the [original optional facade photo commission](https://github.com/kauevestena/gsa-spec/blob/e5b76d170bf32f7c4a93dd795b09a8bcea76cdc2/specs/proc-fachadas-offers.md). Use `/gsafacadeworksheet 0 85 80 yes yes 02,08,09` for a prepared passing example. This is the optional job’s 85% area threshold, not HIST-01’s 90%; all assigned facades are still required. Add `pt` before the seed for Portuguese. No job starts and no Coords are paid.

Try `/gsaenergyworksheet 0` (foothill) or `/gsaenergyworksheet 1` (ridge) for the [original optional Serra utility pole inventory](https://github.com/kauevestena/gsa-spec/blob/2994eed939dcbb3e8fa4367521f121fb46673cc9/specs/proc-energia-offers.md). `/gsaenergyworksheet 0 4 80 yes yes yes 02,05,08` compares reported absolute position RMSE, usable photos, protected input, privacy, format and assigned poles against the original playable review. The 4 m limit is a game value, not a field-survey recommendation. Add `pt` before the seed for Portuguese. No contract starts, and no actual upload, purchase or settlement is performed. The offer generator accepts any canonical unsigned 64-bit decimal seed, including those beyond JavaScript’s safe integer range. Each seed reproduces the original deterministic target list and commercial offer; viewing one does not accept it.

Use `/gsageopedia sepia en` or `pt` for the [original Daguerreotype display reference](https://github.com/kauevestena/gsa-spec/blob/e6f5949903aa96c2b0dcf91febdf006e5fbd31f6/specs/daguerreotype.md). It explains why display styling is separate from survey imagery; it does not enable a filter in MTA.

Use `/gsageopedia port-foreman en` or `pt` for [Mestre Bastos’s original dock warning](https://github.com/kauevestena/gsa-spec/blob/82e0404fc7d5fa8e25a992865cdc18e3f0a00d16/fixtures/port-foreman-cue/0.1.0/cue.json). This is optional dialogue; it does not start an encounter or switch game modes. Use `/gsageopedia test-track en` or `pt` for the [original test-track dialogue](https://github.com/kauevestena/gsa-spec/blob/7f8756f6c2514a569ed6e13d4ff453c6897dde9c/fixtures/original-test-track-cue/0.1.0/cue.json) beside the lever-arm lesson. Use `/gsageopedia workshop-voices en` or `pt` to read [Arnaldo’s original Arcade and Technical prompts](https://github.com/kauevestena/gsa-spec/blob/617dfc6a57581078b2ca1801172d5fd6fcf0f114/fixtures/original-workshop-cues/0.1.0/catalog.json). Use `/gsageopedia field-dispatch en` or `pt` for the [original field time-trial and landmark prompts](https://github.com/kauevestena/gsa-spec/blob/0458452bc94839ad3035a3ccc710628ef2692068/fixtures/original-field-dispatch/0.1.0/catalog.json). This reading starts neither activity.

Try `/gsaparkingpractice funds pt` or `/gsaparkingpractice pay en` to rehearse the [original parking offer](https://github.com/kauevestena/gsa-spec/blob/282fe53428b9a6ecfb23c1401d53c7c38966f764/specs/original-parking-offers.md). Use `refuse`, `leave`, `calm`, or `eligibility` for the other prepared cases. This private practice never touches actual parking, balance, cosmetics or saves.

Try `/gsadogpractice treat en` or `pt` for the [original bicycle dog encounter](https://github.com/kauevestena/gsa-spec/blob/735730822e41d09ba01ea62bd65c57298f713f23/specs/original-bicycle-dog.md), or `/gsadogpractice` to list the ten prepared cases. The private rehearsal does not spawn a dog or change Gimbalina, captured photos, balances, or saves.

Use `/gsageopedia radio-original en` or `pt` for [Professor Helena’s original Geodesy FM dialogue](https://github.com/kauevestena/gsa-spec/blob/831a809340c84a49c95b30358409a8b34c492c62/specs/gameplay.md#geodesy-fm--geodésia-fm). The existing `radio` page still gives the plain-language explanations. The original dialogue does not start a broadcast or supply a navigation observation.

For the [original localized subtitles](https://github.com/kauevestena/gsa-spec/blob/16b116ca6b30615ad1536eae2c1231ce263c809b/fixtures/original-radio-locales/0.1.0/catalog.json), use `/gsageopedia radio-geodesy-short en`, `/gsageopedia radio-multipath en`, or `/gsageopedia radio-carrier en`. Use `pt` for Portuguese. These are read-only archives, separate from Helena, without audio or changes to the shared RTK timer or eligibility.

Use `/gsageopedia news en` or `/gsageopedia news pt` for anchor Lucas’s three [São Datum News bulletins](https://github.com/kauevestena/gsa-spec/blob/d27e09708bda5f2af702ddaa523ad6a558cb6f38/specs/sao-datum-news.md). This is a transcript, not a live broadcast or a mission update.

Use `/gsageopedia waterfront en` or `pt` for DJ Sol’s three [original Orla Trópica FM transcripts](https://github.com/kauevestena/gsa-spec/blob/d55e69a762606776a8aab8288791c716dc52a6f5/specs/orla-tropica-radio.md). This is a fictional archival program, not music playback or live weather.

Use `/gsageopedia marks en` or `/gsageopedia marks pt` for the [original entry on the Zero Stone and the Commerce Clock Bench](https://github.com/kauevestena/gsa-spec/blob/108dfc07cf90380d946938ae8b6670bd6fa4e185/specs/geopedia-survey-reference.md#survey-marks-and-historical-geodesy--marcos-e-geodésia-histórica). Reading it neither registers an occupation nor certifies a mark as control.

[Story Dispatch](https://github.com/kauevestena/gsa-spec/blob/108dfc07cf90380d946938ae8b6670bd6fa4e185/specs/progression.md#L43-L46) will not accept a new story contract while paid University or City Hall work is open. Review or finish the paid job at its desk first. Starting the story again does not overwrite an existing assignment. This check does not change campaign saves, settlement, or practice.

Use `/gsalandmarkdrill edge`, `short`, or `repeatvisit` with optional `en` or `pt` to compare prepared occupation examples. The drill teaches the 4 m horizontal limit, 5 s hold, and original one-time reward. It does not place or occupy a landmark, unlock history, or change the player's save or balance. It uses the [shared prepared cases](https://github.com/kauevestena/gsa-spec/tree/3ec96dc625d52d1d200b89d0eb7a32114886d7b8/fixtures/survey-landmark-occupation/0.1.0).

Use `/gsalandmarkdrill first en history` or `/gsalandmarkdrill other pt history` to preview the [original bilingual entries](https://github.com/kauevestena/gsa-spec/blob/53f8e616c30208894c537afd7cfc7133be42e649/fixtures/geopedia-collectible-reading/0.1.0/catalog.json) after an eligible rehearsal. This does not unlock history in live play.

Use `/gsagimbalina corn`, `retreat`, or `office` to read a prepared example of the original companion rules. Add `pt` for Portuguese. The practice does not change the campaign, inventory, or camera. Use `/gsagimbalina subtitle en` or `/gsagimbalina subtitle pt` to read the [original corn reaction](https://github.com/kauevestena/gsa-spec/blob/9ef41b30436ba28278b02d07e44d73d0a7bff18a/fixtures/gimbalina-voice/0.1.0/cue.json) privately without running a practice replay.

Use `/gsafleetlooks` or `/gsafleetlooks pt` to read the original fleet’s nine paints, stickers and horns. The Coords amounts are catalog references only. No item can be bought or equipped from this command.

Use `/gsadetour [bypass|blocked|overlap|calm] [en|pt]` for prepared original city-event examples. It explains a signed detour, refusal to close the only bridge, and expiry of overlapping closures. It does not start events or close live roads.

Use `/gsaeggpractice closure`, `reload`, or `nextday` (optional `en` or `pt`) to replay the original F18 golden-egg reward rules. Closures do not consume a slot, reloads do not repeat a reward, and the next campaign day has new IDs. These [shared prepared examples](https://github.com/kauevestena/gsa-spec/tree/f1d89063ac87d43783639799468c521594aba254/fixtures/golden-egg-ledger/0.1.0) do not place eggs, save progress, award Coords, or change the clock.

## Bus Corridor clock check (training only)

Use `/gsastory hist-05 brief en` or `/gsastory hist-05 brief pt` for the original localized title and summary. The briefing does not start the mission, change the game clock, or unlock the Kombi.

Both Lua test lanes replay the [12 shared original bus-lane cases](https://github.com/kauevestena/gsa-spec/blob/848ebd403ed6abc6d92a82b1d4cfeb1be44d9ee8/fixtures/hist-05-lane-window/0.1.0/cases.json). They cover the 10:00/16:00 boundaries, entry versus exit, sandbox's movement-only bypass and the next day's clock. This offline check covers only lane position and time, not live MTA play or mission credit.

After Act 1, `/gsastory hist-05` gives the next practice step based on the verified car quote and your career balance: paid City Hall work, purchase review, or deployment of a wagon you already own. Reading the briefing spends nothing and cannot start the mission. The [original campaign voices](https://github.com/kauevestena/gsa-spec/blob/69fe75a6553b2f6274f54890605ebaaf3d65aa6d/specs/progression.md#hist-05--bus-corridor--adaptation-handoff-proposed) guide the briefing; Mestre Bastos speaks for the commission, while City Hall remains the client.

For a live position and clock check after buying the survey wagon, drive it to clear level outdoor ground and run `/gsabuslane start`. The initial heading defines local north; the modeled Port leg runs 230 m straight ahead and the Waterfront leg runs 230 m to the right of the starting corner. Use `/gsabuslane check` to see whether the current position is inside the original lane width and whether the in-game time is in the 10:00–16:00 survey window. `pose` shows the wagon’s physical heading, pitch and velocity in that local frame, not a GNSS/IMU estimate. `cancel` clears the temporary layout. This does not place lanes or signs in San Andreas, take panoramas, start HIST-05, or pay rewards. Use `/gsabuslane waypoint port-02` (or `port-01` to `port-03`, `waterfront-01` to `waterfront-03`) to read live east/north offsets to the modeled centerline opposite that stop, not to the sign outside the reserved lane. These are reference offsets, not directions on the San Andreas road network. Use `/gsabuslane preview` inside the modeled lane during its survey window to see which reference stops the current wagon pose would frame in a clear simulated scene. It does not use San Andreas obstructions, photograph anything, or evaluate quality. Use `/gsabuslane snapshot` under the same lane and clock rule to remember one framing, then `/gsabuslane snapshot last` to review its time, lane-relative position and facing result after moving. A new snapshot replaces it; leaving the session or clearing the plan discards it. While in the lane during the survey window, use `/gsabuslane snapshot compare` to compare the current and remembered framings. It reports horizontal separation and which modeled stops appear in both, only one, or neither framing. If some stops are absent from both, it gives east/north offsets to the closest unframed stop’s modeled centerline, not a driving route or radar marker. If a stop appears in just one view, plan a second separated view that includes it rather than counting that single framing as complete. Turning without moving gives zero separation. For a stop in both views from different wagon positions, the ideal, clear-scene rehearsal reports whether any face pair meets the shared 5° acute-angle and forward-ray checks. This is planning, not a measured parallax, overlap, quality or capture verdict. Nothing enters the Office, career or saved game. Use `/gsabuslane signals` to compare four worked examples of blocked sky and forward or reverse travel. These are fixed exercises, not an observation of your actual surroundings or a campaign gate.

Use `/gsabuslane readiness` to see the modeled lane and clock while the actual capture readiness remains explicitly unknown. The optional examples `nominal`, `no-nav`, `fled`, `no-power`, and `five-free` exercise the [shared original panoramic resource preflight](https://github.com/kauevestena/gsa-spec/blob/88ba40537990337ca4421bdcc8fd1563c63afa51/fixtures/hist-05-capture-readiness/0.1.0/cases.json) with prepared resource values at the current practice position/time. Six image storage units must fit; the examples do not measure live navigation, battery, Gimbalina or storage, take images, start HIST-05, or award progress.

The server-only `GSA.bus_sweep_outcomes.reduce` now separately represents the [original normal-path per-face scheduler outcomes](https://github.com/kauevestena/gsa-spec/blob/a83a31df458ab328dd790dfbe46398b1bb8c87c9/specs/hist-05-original-sweep-outcomes.md): after a ready preflight, the 2 Hz tick gate precedes sequence/queue refusal, each accepted face consumes one virtual unit even when quality fails, and only passing faces contribute their unique target IDs. The seven fixture cases are prepared states and results; this reducer neither takes an image nor deducts real storage, qualifies navigation, or settles HIST-05.

Use `/gsabuslane snapshot second` to keep a second modeled view while you are inside the lane during 10:00–16:00. Then use `/gsabuslane snapshot pair` in the same wagon and practice session to replay those two framings, even if you move or the window closes. It cannot add a new view or direct you from your current position. Starting a new first snapshot clears the previous second. Use `/gsabuslane snapshot clear` to forget both temporary framings without resetting the corner or the radar guide, even after the survey window closes. The comparison still uses the shared acute angle and forward rays; it is not live capture, image quality, or Office acceptance.

Use `/gsabuslane marker port-02` (or any of the six reference stops) to place one private radar dot on the modeled lane centre opposite the sign. It is a rehearsal aid, not a routed street, actual stop, or permission to survey outside 10:00–16:00. Use safe terrain. A new selection replaces the dot; `marker clear`, leaving the wagon, changing dimension or interior, or ending the practice removes it. No capture, delivery, or progress is recorded.

After setting the corner, `/gsabuslane guide start` plots one private practice point at a time: the three Port stations from the far end, the corner, then the three Waterfront stations. In the modeled lane during 10:00–16:00, use `guide next` within 4 m of the current point to move the radar dot. This is an optional orientation rehearsal and the 4 m cue is not a survey criterion. Use safe ground and `guide clear` to leave the guide. No camera capture or campaign record is created.

Use `/gsabuslane deadline 16:15` before buying the wagon or starting a rehearsal to preview the [original delivery clock](https://github.com/kauevestena/gsa-spec/blob/ca0ade65c2c23d637b6e1d7df5b8b500373a54ab/specs/progression.md#hist-05--bus-corridor--adaptation-handoff-proposed). Enter any 24-hour starting time, or omit it to use the displayed in-game time. After accepting hypothetically at 16:15, the lane next opens at 10:00 the next day, delivery is recommended by 22:15 that evening, and the contract expires after 04:15 on day three. This preview does not change the game clock or run a live deadline. The [shared 22:00 example](https://github.com/kauevestena/gsa-spec/blob/a67496d45a1c7f2421d1fb7e9790a15d34ca9869/fixtures/hist-05-delivery-clock/0.1.0/cases.json) labels the day-three 10:00 reopening as the last eligible instant. One second later the lane is still open, but the contract has expired. The clock alone cannot qualify a delivery.

An offline HIST-05 replay keeps the simulated camera motion separate from the navigation solution. It initializes from explicit GNSS and heading observations, accepts IMU updates through an absent GNSS fix, and rejects a shutter paired with a different estimator epoch. The separate-clock replay entry uses elapsed sensor time for exposure and estimation, and game time only for the original lane window. A replay can synthesize the original car's autonomous fixes using explicit sky, multipath, shared error and noise inputs; it does not claim RTK or model the MTA sky live. The original conventional heading model requires a usable fix and at least 0.5 m/s forward; parked or reversing wagons do not get a fresh bearing. This validates the replay boundary only; live sensor simulation and panoramic capture are not wired into the lane rehearsal.

When comparing practice framings, MTA separates a nearly parallel pair from a pair that crosses behind one camera. Move farther along the open lane if the smaller angle is under 5°, or reframe the sign so both rays point toward it. Turning the wagon in place is not a second position. These messages use the existing [shared acute-angle rule](https://github.com/kauevestena/gsa-spec/blob/fe87c234f6b1de23c2f9c560fdae06de394442b9/specs/camera-conformance.md#convergence-gate); they neither collect evidence nor certify an inventory.

`/gsasurveywindow` privately compares the [current MTA game clock](https://wiki.multitheftauto.com/wiki/GetTime) with the [original Bus Corridor capture window](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Core/World/BusSurveyCorridor.cs#L29-L32): 10:00 inclusive to 16:00 exclusive. This clock check does not unlock the mission, open a lane, permit captures, or write progress. Bus Corridor itself is not playable in MTA. Tested with server API doubles; native client interaction is unverified.

## Standalone control and check practice

Use `/gsacontrolpractice` to see two public East references and synthetic observations. Inspector Bia's [shared quality-review cue](https://github.com/kauevestena/gsa-spec/blob/2bc67c2f1f7b94f345b3a89b139a549588d1bc78/specs/gameplay.md#L17), adapted from the [original campaign](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Missions/Campaign/Act1ClosureAndFullCampaignScripts.cs#L664), explains why the check stays out of the fit. Use `/gsacontrolpractice fit` to get the offset from only the two controls, then `/gsacontrolpractice reveal` to compare a separate prediction against its previously withheld synthetic reference. The signed residual describes where the prediction lands; it does not adjust the fit. This [HIST-01 worked example](https://github.com/kauevestena/gsa-spec/blob/b93282fa7a9f3343c54a3dbfad35d8cb1b87eb40/specs/hist-01-control-lesson.md) replies privately, forgets the fit when you disconnect, and does not affect any save or campaign gate. Tested with server API doubles; native client interaction is unverified.

## Standalone viaduct coverage practice

Use `/gsaviaductpractice west` and `/gsaviaductpractice east` to compare two prepared surveys with the same 2,000 returns and 89 covered cells. The original [viaduct Office recollection rule](https://github.com/kauevestena/gsa-spec/blob/6c7238ee232d832b0d4fb6d1f5cc72b21e7386ec/specs/hist-07-underside-cloud.md#office-recollection-sections) points you to different sections. Compare `pass` for the required 90 cells, or `density` for coverage that passes but has only 1,999 returns. This replies privately, does not use your account, and does not start, upload or settle a mission. The command path is tested with MTA API doubles; native client interaction is unverified.

Try `/gsaviaductpractice pad west 0 8 0` and `/gsaviaductpractice pad west 3 4 7` to compare horizontal distance with the original inclusive 8 m three-dimensional radius. Offsets are east, north and up in metres from the named pad. Checking a location does not upload a scan.

For a walk-through in the native scene, use `/gsaviaductpractice field start` outdoors where there is room to travel east. Your current point is the west practice pad; the east pad is 120 m along world +X at the same elevation. Private amber (west) and blue (east) radar dots show the centers only. Move normally, use `/gsaviaductpractice field status` to check the live 3D distances, and `/gsaviaductpractice field stop` when done. This is translated practice geometry, not the São Datum route. Use `field offload` while inside either pad to protect one of two pre-recorded example batches, and `field review` at any location to see only protected returns. Merely entering a pad does not change what Office sees. The same pad can protect both examples. After the cloud passes, `field form` shows the V02 cue; submit `field form <h> <H>` to correct the height form against the same protected practice cloud. All handoff state is in-memory practice. No prompts move the player, record a scan, write a save, or award campaign credit. Tested using server API doubles; the native server can register the command, but an MTA client walk-through is not yet verified.

Compare `/gsaviaductpractice handoff pending` with `/gsaviaductpractice handoff protected` to replay the [original field-to-Office handoff](https://github.com/kauevestena/gsa-spec/blob/37290f938c5739dbeb6516455595b16559c3914b/specs/hist-07-viaduct-field-pads.md). The same synthetic drive fails cloud review while the east half is pending and passes the cloud checks after both uploads are protected. The separate height-form check still applies. The examples do not upload actual data or change your campaign.

Use `/gsaviaductpractice office` to try the [original form-correction lesson](https://github.com/kauevestena/gsa-spec/blob/37290f938c5739dbeb6516455595b16559c3914b/specs/progression.md#hist-07--viaduct-inspection--height-form-handoff). A fixed synthetic cloud passes both grid and underside panel checks. The command gives the published V02 cues; submit `/gsaviaductpractice office <h> <H>` in metres. Swapping the two heights calls for correcting the form, not rescanning. This uses the same example cloud for every attempt and awards no campaign credit.

## Standalone height-reference practice

Read the [original Viaduct Inspection briefing](https://github.com/kauevestena/gsa-spec/blob/0492d3ef14d2e65929db11041db465bb2602fb88/specs/progression.md#hist-07--viaduct-inspection--height-form-handoff) with `/gsastory hist-07`. It cannot start the mission. Use `/gsaheightpractice` for the published h and N_g values at V01–V03 and the relationship H = h − N_g. Then use `/gsaheightpractice V01 <h> <H>` (or another control) with two decimal heights in metres. The exercise replies only to you and does not reveal the expected answer, save your attempt, or affect the campaign. It is not an office form or a playable viaduct mission. The command path is tested with MTA API doubles; native client interaction is unverified.

## Standalone Night of Rain practice

Read the [original Night of Rain briefing](https://github.com/kauevestena/gsa-spec/blob/0492d3ef14d2e65929db11041db465bb2602fb88/specs/progression.md#hist-08--night-of-rain--briefing-and-recovery-handoff) with `/gsastory hist-08`. It is separate from the drill and cannot start a mission. Use `/gsarainpractice` for Inspector Bia's synthetic upload and predict whether A and G survive. Compare `/gsarainpractice off` with `/gsarainpractice on`: A stays because two dim returns outside the road still support it, while the bright but isolated G disappears with the recipe on. Both reviews start from the same raw returns and then clip to the same road bounds. This is private teaching feedback, not the rainy-night mission, an Office submission or a campaign award. Use `/gsarainpractice layout office` to compare the [original Office pavement crop](https://github.com/kauevestena/gsa-spec/blob/56ac1010e8d147d0e88303ef4e91d36f7974c024/specs/hist-08-original-office-crop.md) with the wider driving footprint: the outer pads lie in the approaches, outside review. Use `/gsarainpractice layout stations` for the [original range-frame origins](https://github.com/kauevestena/gsa-spec/blob/5ad9842c240d53a68f23f05f954f76f3a8d6a164/specs/hist-08-original-range-stations.md) and two midpoint tie examples. Use `/gsarainpractice layout ranges` to recover a synthetic pose from eight [original-style recorded ranges](https://github.com/kauevestena/gsa-spec/blob/78aa87d994d6eb673c666531f473fa158080ae0d/specs/hist-08-original-range-replay.md), without the capture pose or a live sensor. Use `/gsarainpractice layout replay` to project seven [recorded polar returns](https://github.com/kauevestena/gsa-spec/blob/34eb0ca4650ce3c96b473c40e8ae6e384af7491a/specs/hist-08-original-polar-office.md) and compare the original Office crop with the recipe off and on. Use `/gsarainpractice layout density` to compare [separate coverage and density thresholds](https://github.com/kauevestena/gsa-spec/blob/ef6a11c3bd943176153865c8147fd905b54d4417/specs/hist-08-original-office-density.md) without approving a delivery. Use `/gsarainpractice layout accuracy` to compare [the original panel accuracy checks](https://github.com/kauevestena/gsa-spec/blob/b6b27ef3730cdbb21ee1886475466cd756d4bd3d/specs/hist-08-original-office-panels.md) using prepared returns. Use `/gsarainpractice layout field` for the [original platform, rain, clock and L5 recording rules](https://github.com/kauevestena/gsa-spec/blob/dc53686f777cc9fc6854222c5e35206e83aec072/specs/hist-08-original-field-gate.md). Use `/gsarainpractice layout closeout` for the [original difference between valid geometry, the mandatory recipe, and settlement](https://github.com/kauevestena/gsa-spec/blob/e900d4d7042d3305f8d21cb1d57b0a3adb2f7104/specs/hist-08-original-office-closeout.md). Use `/gsarainpractice layout offload` to compare the [original pad range and failure handling](https://github.com/kauevestena/gsa-spec/blob/43ef6f05474092615c35817589745cecf6945f15/specs/hist-08-original-offload.md). Use `/gsarainpractice layout pending` to see why 6.000 m fits but 6.001 m is discarded, why 999 → 1,000 returns costs no extra unit, and why a pending or uncalibrated slice cannot count in Office. This example neither captures data nor changes your vehicle. Use `/gsarainpractice layout cumulative` for the same prepared upload compared before offload, while a batch is pending, and with the Office recipe off and on. These private comparisons do not submit data or pay. Tested with MTA API doubles; native client interaction is unverified. Use `/gsarainpractice layout recovery` to see why the selected recipe survives a reload but the old report does not, and why a second delivery does not earn another credit. This uses the [shared prepared recovery trace](https://github.com/kauevestena/gsa-spec/blob/1f6b7e2663604175e9567b9dfb7db8c680426c54/fixtures/hist-08-original-resume-settlement/0.1.0/expected.json), not your save or a live Office.

For the [original overnight delivery window](https://github.com/kauevestena/gsa-spec/blob/af1e261593a19c10777a9f723fba44e126edb20c/specs/hist-08-calendar-window.md), use `/gsarainpractice deadline midnight|due|late|edge|expired`. Acceptance at 21:00 gives a 03:00 target and a 04:30 inclusive boundary. The Office delivery attempt sets the time, not capture or offload. The command is a prepared comparison, not a live clock, payout or mission.

Use `/gsarainpractice weather start|edge|expired` for [the original forced rain and manual lock](https://github.com/kauevestena/gsa-spec/blob/472a7768dbeeffd869e9a3d1e0ec9543c81e7464/specs/hist-08-rain-weather.md). These are separate planning examples; they do not change the MTA world or expire a real job.

The internal HIST-08 course frame can place the original survey geometry at unit scale on a separately modeled MTA course. It checks west and east anchors 300 m apart and an independent point 4 m north of the west anchor, all at road height. Lane and field tests still use the original gates, including uncalibrated returns and the open height bounds. This does not select or verify a San Andreas location, attach a vehicle or start a mission. The offline `tools/export_rain_course.py --fixture …/surfaces.json --output …` tool accepts the exact [shared course surface fixture](https://github.com/kauevestena/gsa-spec/blob/33ea9fc8ef921db0e41cac6600bd4eba869a9f45/fixtures/hist-08-original-course-surface/0.1.0/surfaces.json), and generates the four original solids as OBJ source and collision boxes. The model pivot is 150 m east of the nominal west anchor; there is one continuous 330 m slab. Those files are not a loaded MTA DFF/COL kit.
 The separate `tools/build_rain_course_models.py` converts the pinned fixture with the same pinned DragonFF revision as the Harbor kit (supply a local copy with `--dragonff`, plus `--fixture` and `--output`). Generated native files are in the optional `gsa_rain_course` client resource, which replaces no model when started. A separate client script can call `mountRainCourse(west, east, north, dimension)` only after joining a nonzero outdoor private dimension. The two level endpoint anchors are 300 m apart, with an independent check 4 m north of the west one; the object uses the center pivot. The kit removes its local object and allocated model on leaving the dimension/interior or stopping the resource. It neither stages a player nor starts a mission. Tests cover binary assets and the mocked client lifecycle, not live MTA collision, streaming or playability.

For an isolated client check, use an operator-provided private outdoor instance and mount the kit explicitly. Walk to within 25 m of each station, then call `exports.gsa_rain_course:inspectRainCourse(section)` from the test client script for `west`, `middle`, `east`, `west_end` and `east_end`. The three pad checks should report +0.04/+0.08/+0.12 m above the adjacent deck. At each road end the ray 0.10 m inside must hit this kit, and the ray 0.10 m outside must miss. The probe rejects stock geometry and will not run outside the private instance or before the object streams in. Record actual results and visually inspect the slab from both ends. These probes do not move the player, alter the course, or prove a driveable mission.

To run the same checks without writing a client script, copy `tools/mta-test-resources/gsa_rain_course_check` to your disposable server's resource directory alongside the core course. Fill in `placement.lua` using your own verified site. Start `gsa_rain_course` and then `gsa_rain_course_check`. Once already in that private outdoor dimension, run `/gsaraincoursecheck mount`, walk to and check each named station (for example `/gsaraincoursecheck west`), then run `/gsaraincoursecheck stop`. Commands are client-local, do not move anyone, and report no evidence to the server. With no configured site the console refuses to mount. Keep it off public/campaign servers.

The bounded [original protected input replay](https://github.com/kauevestena/gsa-spec/blob/9a6ccaa0bebc2bed97dea4886af090365662bb93/specs/hist-08-original-protected-input.md) is a headless conformance path with no player entry. It georeferences calibrated recorded returns from a detached protected view, preserving source pass order. Pending payloads never contribute to review. A cumulative headless check runs both recipes from the same protected view and reports coverage, density, panel accuracy, and the original feedback. The replay is capped at 256 returns, too few to qualify a full avenue survey. A separate measured-input trace applies the [original 6 m cutoff before storage](https://github.com/kauevestena/gsa-spec/blob/43806619fae0d639053a0d1b0007f45dd2873946/specs/hist-08-original-pending-trace.md), uses the nominal L5 mount, preserves calibration and produces only a detached pending packet. It does not submit, upload, or settle a mission.

## Standalone Serra boundary practice

Read the original commission with `/gsastory hist-09`. Use `/gsaserrapractice` before comparing `agree` and `recheck`. Run `/gsaserrapractice shot` to reduce one raw reading with the original east-origin azimuth and instrument height. Use `/gsaserrapractice layout 1` (up to 6) to compare the original mark’s published prism coordinate, station grounds and instrument elevations. This is a reference, not a port route. Both pairs show a 2 m horizontal difference from the published mark. Only the first passes the separate 3D repeat check. This private, synthetic exercise uses the [original per-mark review](https://github.com/kauevestena/gsa-spec/blob/dce068bf38de3d686fd1f68d342c475285008f43/specs/hist-09-boundary-pair-conformance.md) without editing the historical coordinate, writing a campaign save or delivering HIST-09. The MTA client was not playtested.

Use `/gsastory hist-09 summary en` or `/gsastory hist-09 summary pt` to read the [original story title and summary with the chosen survey subtitle](https://github.com/kauevestena/gsa-spec/blob/cedeed21c25617b8cfdca8fce24253c2b1b3a992/fixtures/hist-09-original-briefing/0.1.0/card.json). This does not start the original mission or the separate practice drill.

Use `/gsaserrapractice inventory pending` to see why five protected pairs and one pending field pair are not a complete delivery. Try `protected`, `repeat`, or `unconfirmed` to compare all six protected pairs, a failed 3D repeat on mark 04, or a good repeat below the horizontal displacement limit. These prepared examples follow the [original six-mark protected Office gate](https://github.com/kauevestena/gsa-spec/blob/145e3b9804922649e9be114331210cd6698a6b8b/specs/hist-09-protected-office.md); they do not use your survey, approve a contract, edit the cadastre, or pay a reward.

## Optional University sidewalk commissions

The optional University sidewalk commissions are separate from HIST-03. The survey core now binds captures and reviews to the exact published segments of each of the [four shared offers](https://github.com/kauevestena/gsa-spec/blob/3cd0d2c66d35892843be0c3cb24701ab06fde64e/specs/proc-calcadas-offers.md). Use `/gsasidejob` for the starter field exercise. With a logged-in account, set up on clear, level ground with `/gsasidejob start`, follow station guidance on foot, then use `redact` and `qc`. The on-foot camera stands in for the handcart. Only the loop B seed 3 exercise is exposed here; the full board, career payout and vehicle unlocks are not wired to it yet.

Use `/gsauniversity accept` for the separate starter commission with protected evidence. Capture and redact the field batch, then return to the temporary field desk at the setup point. Use `/gsauniversity offload` to save a checksum-verified copy and `/gsauniversity review` to review only that copy. Retakes and newly applied privacy masks stay in the field until they are offloaded. An approved review previews the MTA quality-adjusted quote. Image usability and independent check accuracy affect the amount; this port has no time modifiers or reputation bonus schedule. Review still does not submit. At the field desk, use `/gsauniversity submit` to commit an approved receipt for the exact protected batch. The submitted evidence is read-only. At the desk use `/gsauniversity claim` once to add the quality-adjusted Coords to the career balance and record the separate University XP and reputation award. It does not advance HIST-03, unlock a vehicle or change any gate. The default offer is original Loop B seed 3 (05, 07 and 08). The second starter offer is seed 7 (05–08): use `/gsauniversity 7 accept` and prefix each following action with `/gsauniversity 7`. They have separate field desks, protected batches, receipts and one award each. Finish or cancel an active University commission before accepting another. The original `/gsasidejob` exercise remains separate.

Loop A seed 2 uses the campaign bicycle and surveys segments 01, 02 and 04. Use `/gsastorybike` to deploy the bicycle you own, then mount it as the rider. On level outdoor ground, use `/gsauniversity 2 accept` to set up the route and its field desk. Follow `/gsauniversity 2 status` and use `/gsauniversity 2 capture` while riding your own bicycle, stopping at each station so the image stays sharp. Cover both passes and the published controls. Use the same prefix for `redact`, `offload`, `review`, `submit` and `claim`; dismount at the original desk for offload, review, submission and claiming. A borrowed bicycle or passenger seat does not qualify. For seed 8, use the same commands with `/gsauniversity 8`. It adds segment 03 and tracks a separate setup, protected batch, and receipt. The Lua regression covers this workflow; a native client ride is still pending.

Finish or cancel an existing paid University or City Hall drainage job before accepting a new one on either board. Existing assignments stay available to review or finish, and unpaid practice is separate.

Use `/gsauniversity offers` to see which seeds are in progress, submitted and still awaiting a claim, or already paid. The board reports verified receipts only and never issues credit or changes a contract.

The remaining original target selections are also available. Loop B on foot: seeds 1 (06/07/08), 5 (05/06/08), and 17 (05/06/07). Loop A on your owned bicycle: seeds 14 (01/03/04), 32 (02/03/04), and 62 (01/02/03). Use the seed prefix for every command. Every offer keeps its own field desk, protected batch and one-time award; an earlier upload on the same street cannot satisfy a new offer.

For a separate City Hall drainage rehearsal, use `/gsacitydrainpractice`: seed 7 covers eastern manholes 07, 09, 11 and 12; seed 8 covers western manholes 01, 03, 04 and 05. Full-route seeds 21 and 22 cover all six eastern (07–12) or western (01–06) drains. Use the seed prefix for every action. Set the field desk with `start` on clear, level outdoor ground, follow the paired stations from `status`, and use `capture`. Redact the field copy, then return to the desk on foot for `offload` and `review`. Retakes do not change the protected copy until you offload again. This rehearsal uses a simulated camera and does not issue Coords, settle HIST-02 or unlock vehicles.

For paid City Hall work, log in and use `/gsacitydrain offers`, then `/gsacitydrain start 7` (or 8, 21, 22). Follow `status` and `capture`, then return after `redact` for `offload`, `review` and `settle` at the original desk. Only the protected paid assignment counts; practice observations do not transfer. Time counts while logged in, not while offline. The original due and expiry limits are eight and twelve in-game hours. Each offer pays once, and `/gsastoryshop` includes only verified City Hall receipts; City Hall standing does not unlock story missions or change prices.



### HIST-10 · Ghost Construction reference

Use `/gsastory hist-10` for the original [briefing handoff](https://github.com/kauevestena/gsa-spec/blob/e3566d37c54a8111849685f1282f4101468d86aa/specs/progression.md#hist-10--ghost-construction--briefing-handoff). City Hall is the client and Dona Clara leads. The original Calm City upload has the same survey and delivery checks without the Cement Cartel pursuit. Reading this reference does not start HIST-10, unlock the van or finale, or write campaign state.

The [isolated Office replay](https://github.com/kauevestena/gsa-spec/blob/85da9f5dedb9186f243b72b9f3bd77125508299a/specs/hist-10-works-delivery-conformance.md) checks prepared side counts, cloud quality, protection, and input presence. A missing side can fail despite 90% overall coverage. This replay does not take live scans or process a campaign delivery.

In `/gsaworkspractice`, compare `gap` with `even`: both have 360 of 400 cells, but one is short on the south side. Compare `office`, `uncalibrated` and `field`: the prepared cloud passes in all three, but only the protected field batch with a calibrated worksite slice qualifies. The drill is private and awards nothing. The `transfer` and `moved` scenarios use the original four-second field-pad reducer: 0.50 m/s stays eligible, 0.51 m/s interrupts; a completed countdown only requests a commit. Nothing is protected or credited in this drill.

The [original authored worksite scan surfaces](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityPortWorksSurvey.cs#L126-L175)
also have an isolated ENU ray reference. It includes the Port deck, four check panels, columns and unfinished deck, but not the painted roads or upload pads. The ray limit is six metres or the shorter sensor limit. This is not a full city raycast, a capture adapter, or a deployed MTA map.

An isolated L4 capture replay takes simulated pulse measurements at 60 Hz,
keeping the scanner's 50 m nominal profile separate from the authored 6 m ray
limit and after-noise cutoff. It stores measured polar returns, worksite ranges
and a copy of the estimated mount. The pulse/noise source remains provided by
the replay, not a native player sensor.

The isolated opaque-surface detector uses the original concrete fallback,
incidence response, seeded range noise and rain returns. Wet nominal range
is 40 m, but the ray still stops at 6 m; a rain or noise return beyond 6 m
is excluded from the captured worksite slice.

The isolated [Office panel review](https://github.com/kauevestena/gsa-spec/blob/91223a37bd8d5b343373c1428c867d31c38420c1/specs/hist-10-works-office-panels-reference.md)
checks absolute per-panel RMSE separately from signed height differences between
adjacent panels. Shared numerical cases exercise both sample populations; a
measured single-strip replay cannot certify all panels. This is not a playable
mission or connected to live Office acceptance.

### HIST-10 · Ghost Construction reference

Use `/gsastory hist-10 brief en` or `/gsastory hist-10 brief pt` to read the [original localized title and summary](https://github.com/kauevestena/gsa-spec/blob/c7fc19c2e775f79f38b8b6d2b4f3fdfcd32ce7db/fixtures/hist-10-original-briefing/0.1.0/card.json). Reading does not start the job, unlock the van, or grant ownership.

### HIST-11 · The Great Survey reference

Use `/gsastory hist-11 brief en` or `/gsastory hist-11 brief pt` for the [original localized title and summary](https://github.com/kauevestena/gsa-spec/blob/c58f4057e4431675cf60493db046200618d7de5a/fixtures/hist-11-original-briefing/0.1.0/card.json). This does not start the finale, grant the Engineering MMS Van or complete the campaign.

Use `/gsafinalepractice summary` for [the original Office roll-up](https://github.com/kauevestena/gsa-spec/blob/af1e261593a19c10777a9f723fba44e126edb20c/specs/hist-11-sector-report-rollup.md): compare the limiting row with a citywide average, a tied density result with the first sector, and insufficient roughness data with a numerical failure. This uses prepared results, not your Office submission or payout.

Use `/gsafinalepractice deadline due`, `late`, `edge`, or `expired` to compare [the original delivery window](https://github.com/kauevestena/gsa-spec/blob/470ba5ed5f528b06a6f31c08654789e973e2d462/specs/hist-11-calendar-window.md). Exactly 24 calendar hours is on time; 24 h 30 min reduces Coords by 2.5%; exactly 30 hours is still in the window; one second later is expired. These examples do not run a real timer, take an upload or pay.


Read Arnaldo's original finale briefing with `/gsastory hist-11`. It summarizes the ordinary finale's separate [cell coverage, mean density and independent plane checks](https://github.com/kauevestena/gsa-spec/blob/0492d3ef14d2e65929db11041db465bb2602fb88/specs/hist-11-sector-cloud-replay.md) without opening the mission. In the private `/gsafinalepractice` drill, compare `before`, `after`, `profile`, and `cloud`. Four uploads can still leave Serra uncovered. A passing cloud cannot replace a failed pavement profile, and a passing pavement profile cannot replace a failed cloud. The [shared four-sector witness](https://github.com/kauevestena/gsa-spec/blob/a3f04849ee3211756390a690ba9c3e2283b42e05/specs/hist-11-sector-delivery-conformance.md) drives the same bounded Office review. This does not capture or upload real surveys, settle the finale or unlock anything.

Compare `/gsafinalepractice grid-clustered` and `/gsafinalepractice grid-even`. The same 800 prepared returns over 40 m² give a passing mean of 20 returns/m² in both cases, but the clustered example covers only two of ten cells. The [original coverage and mean-density gates](https://github.com/kauevestena/gsa-spec/blob/fe87c234f6b1de23c2f9c560fdae06de394442b9/specs/hist-11-sector-cloud-grid.md) are separate. Use `/gsafinalepractice grid-thin` for the opposite failure: 58 of 64 cells pass, but 3,199 returns over 160 m² give 19.99375 returns/m², just below 20. None of these comparisons counts as an upload or Office approval.

Use `/gsafinalepractice planes gap` and `/gsafinalepractice planes limit` to compare [two published Old Center road-check examples](https://github.com/kauevestena/gsa-spec/blob/fe87c234f6b1de23c2f9c560fdae06de394442b9/specs/hist-11-sector-cloud-planes.md). At 48 m, the first has no sample in the check box and no RMSE; the second computes an RMSE above 0.05000 m. In the second case the separate 16 m patch is exactly on the inclusive limit and passes. These prepared samples are not control points used to fit the trajectory, and a passing patch does not compensate for a failed patch. No live capture, Office approval, or campaign credit.

Compare `/gsafinalepractice strip covered` and `/gsafinalepractice strip wide-only` to replay [both published Old Center pavement examples](https://github.com/kauevestena/gsa-spec/blob/fe87c234f6b1de23c2f9c560fdae06de394442b9/specs/hist-11-sector-pavement-replay.md). Both use the same number of prepared wide-corridor returns. When all 16 returns at 55–56 m miss the narrow strip, the pavement result drops from 61/64 covered sections (pass) to 60/64 (fail), even though the camera remains usable. The three original gaps stay listed in the passing case, too. No cloud approval, upload or progress.

For a separate geometry drill, use `/gsafinalepractice pad 3 4` and `/gsafinalepractice pad 3 4.001`. The first is exactly 5 m from the Old Center pad; a millimetre more vertical offset lies outside. The command uses horizontal and signed vertical offsets in metres, not your avatar position. It checks geometry only: no capture, transfer, or campaign change occurs.

Use `/gsafinalepractice other-sector` then `/gsafinalepractice same-sector` to hold the prepared Old Center scan batch and speed fixed. The Port pad cannot relabel it; the Old Center pad qualifies to request transfer. Neither exercise moves or protects any data.

The internal Office review can now give separate cloud and pavement results from the same protected, georeferenced sector slices. Cloud duplicate removal does not change the retained pavement fit inputs. A missing independent cloud patch still fails the sector when pavement passes; a passing cloud still cannot compensate for missing pavement stations. This is a review function, not live finale capture, offload, or settlement.

Recorded finale slices can now be reconstructed from their stored station ranges, polar LiDAR returns and capture-time mount, not stored ground-truth positions. The same review also retains a synchronized downward-camera frame when its calibrated slice has no LiDAR returns. A replay accepts already-protected batches only; this does not start a live survey or create protected data.

The isolated finale camera observer follows the [original three-ray camera model](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityFinalPavementSurvey.cs#L155-L183). It probes the authored road directly below the physical van at three lateral offsets on every fifteenth eligible physics tick. Saved chainage, cross-track position and elevation are calculated from the same tick’s measured range solution. An obstructed or missing probe is preserved as occluded. This is a server-side observation adapter, not a live capture route, pending buffer or protected upload.

The isolated L6 capture writer now pairs that observation with [original per-tick LiDAR](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/SaoDatumCityScene.cs#L1575-L1670) under the same sector and range observation. It queries alternate channels, clips to 5 m and checks corridor boundaries against reconstructed coordinates. The physical scanner mount may be misaligned, but the saved mount stays the estimate; such a packet is not valid Office evidence. The separate onboard buffer preserves the [original limits and accounting](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityLidarCapture.cs#L58-L81). Its first slice sets the pending sector even if it carries only a camera frame. Camera-only slices use no return storage and do not qualify for offload by themselves, matching the [original offload prerequisite](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityFactionHazards.cs#L291-L304). No live route, protected upload, mission unlocking or payout is wired.

The pending buffer can lend a detached view of one batch to a future transfer coordinator, but only from its matching [sector pad](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityFinalPavementSurvey.cs#L129-L139). Before writing, the coordinator pins the exact batch digest. An interrupted or unverified handoff retains the same bytes under the same ID. Release requires matching durable-storage and protected-contract receipts. No actual write or progression is performed by the lease.

The original's optional point-cloud view after the finale samples the city scene, not the player's collected or protected LiDAR. Try `/gsafinalepractice view locked`, `scene`, `ordinary`, and `refresh` to compare the [prepared display states and the 30 m refresh rule](https://github.com/kauevestena/gsa-spec/blob/480dd5b2f94fee37eee0fc413538c74aa03ff705/specs/hist-11-postgame-point-view.md). It is a display filter, not a scientific product. In MTA the distinction is explained in the briefing; the display mode is not implemented.

The server core also reproduces the [original four-strip geometry](https://github.com/kauevestena/gsa-spec/blob/414d9e42674edb6992dccbca875b5e0752ac60dc/specs/hist-11-sector-geometry-reference.md): the surveyed surface, driving height, independent check locations, and separate three-dimensional upload radius. It does not place the strips in the game world or connect them to the practice drill.

## Synthetic MMS training (engine smoke pending)

Start in an open flat area with a logged-in MTA account. Press F5 to start or restore, C to capture, move at least two metres east or west, and capture again. The survey HUD shows target markers, capture counts, reconstructed features, QC and position offset. F6 requests QC; F10 delivers; F4 toggles the HUD; P (or `/gsapose`) switches between ideal and noisy GNSS/IMU teaching poses; /gsahelp lists the keys currently bound. Every key is a named command (`gsa_start`, `gsa_capture`, `gsa_lens`, `gsa_pose`, `gsa_qc`, `gsa_deliver`, `gsa_auto`, `gsa_hud`) and can be rebound in MTA Settings > Binds; the HUD shows the bound key. The defaults avoid MTA's console (F8) and the stock `play` gamemode keys (freeroam F1/F2/J, radio F3, scoreboard settings F7, help manager F9, handling editor B). Chat commands remain available. /gsastatus reports reconstructed features, missing features, independent synthetic RMSE and the training ledger. /gsadeliver commits 400 Coords once if QC passes. Leave and reconnect, then /gsastart and /gsadeliver to check idempotency. Guests can experiment but cannot settle durably. The resource does not award GTA money.

This is an interactive HUD teaching increment using three virtual features north of the starting position, an explicitly ideal pose, north-facing handheld or side-looking vehicle-mounted synthetic camera and separate feature completeness and sampled synthetic surface coverage. Bicycle (BMX) and automobile driver platforms use fixed teaching lever arms, side-looking mounts that follow vehicle roll, pitch and yaw and a 5 Hz sampled distance trigger (K or /gsaauto). Capture spacing is 2 m handheld/bicycle and 3 m car. Manual capture remains available. Drive east past virtual targets to the north; reverse direction to see how mounting changes coverage. The north-facing handheld camera stays level. No screenshots, authoritative GTA raycast occlusion, actual facade geometry, privacy processing or hazard simulation are implemented. World-projected markers represent virtual targets and can appear through geometry; they are not evidence of visibility. New training sessions require at least 90% of the 12 m2 synthetic support area (three 2 x 2 m panels, four 1 m2 cells each). Each counted cell requires its center and all four corners to pass frustum, incidence, translational blur and server-defined virtual obstruction checks. Repeated observations do not inflate area. Older saved sessions retain feature-only QC; no migration invents coverage. Rejected exposures produce diagnostics rather than unusable submitted observations. A client-only view ray from the gameplay camera indicates possible GTA world obstruction; it never influences settlement. True GTA facade geometry, authoritative world visibility, full image qualification and playable evidence remain future work. Automatic capture is at the current sampled pose only; missed threshold crossings are not backfilled. Platform switches, teleports and sampling gaps reset distance. Interactive acquisition and account storage still require an in-client MTA playtest.

Run lua5.1 tests/camera.lua resources/gsa and lua5.1 tests/facades.lua resources/gsa (also Lua 5.4). The HUD boundary test runs with mocked MTA APIs and checks per-player snapshots, rejected spoofed requests, command/event throttling and lifecycle reset. Local facade and HUD tests supplement the shared suites.

The test-only [Office fit replay](https://github.com/kauevestena/gsa-spec/blob/7e928e3350b542ed56df09513c2854921de10f1b/specs/hist-11-sector-pavement-fit.md) takes prepared LiDAR stations and the extractor’s gap and rut output. It reproduces the centred east grade, north crossfall, station-centre height and simulated roughness without starting a live Office review or changing campaign progress.

The [centre-strip support replay](https://github.com/kauevestena/gsa-spec/blob/f4f137ccb88cd77a4adc6dd0c67a35949dfde465/specs/hist-11-sector-strip-support.md) distinguishes absent LiDAR, missing usable camera evidence and obscured views before the wider fit. The two replays remain separate and are not connected to live Office or payout.

The test-only [pavement quality replay](https://github.com/kauevestena/gsa-spec/blob/d289bc8b0cf0c6090296059fcc42006fec27d1f2/specs/hist-11-sector-pavement-qc.md) applies the original coverage and separate RMSE checks to prepared measurements. A sector’s pavement can pass while individual sparse sections still carry recollection guidance. The [composed prepared replay](https://github.com/kauevestena/gsa-spec/blob/531c61fe6f31b3bee490a7b386f790b3008d0f56/specs/hist-11-sector-pavement-replay.md) connects centre-strip support, wide station fits and pavement QC without changing the live Office or campaign. The [independent cloud check replay](https://github.com/kauevestena/gsa-spec/blob/6270b973e1a62cca292a3d01efe78862283f0d92/specs/hist-11-sector-cloud-planes.md) tests both original reference patches, apart from cloud coverage or delivery. The separate [scientific sample identity replay](https://github.com/kauevestena/gsa-spec/blob/a09eee68d9a522c0e925bd28e5cd847f038c3b97/specs/hist-11-sector-cloud-unique.md) preserves ordered original measurements and the exact ID-first duplicate rules. The [cloud grid replay](https://github.com/kauevestena/gsa-spec/blob/462b1e00b9c5f3bda2833cfc1cd4597335ecec2c/specs/hist-11-sector-cloud-grid.md) separately checks footprint boundaries, cell coverage, mean density and sparse-cell guidance. Neither replay starts a live mission. The [composed cloud replay](https://github.com/kauevestena/gsa-spec/blob/d40ce1cabfc43023ac027b055df7441b6410831f/specs/hist-11-sector-cloud-replay.md) applies the three components to one prepared sector cloud without tying the result to settlement. The [Office summary roll-up](https://github.com/kauevestena/gsa-spec/blob/0492d3ef14d2e65929db11041db465bb2602fb88/specs/hist-11-sector-report-rollup.md) selects individual sector rows and preserves rework details without recomputing the verdict.

### Leaving before the first exposure

For a logged-in player, starting the training contract saves its location immediately. Reconnect and press F5 to restore the same training area even if the observation log is empty. A cyan marker on the radar and F11 map guides you to the survey start in its original interior and dimension. Outside the capture area, the HUD shows the horizontal distance back to the start.

### Interruption

Dying interrupts acquisition. Automatic capture stops, new manual or automatic exposures are refused until the player respawns, and the HUD asks for a respawn. Observations committed before the interruption, the contract, lens selection and any settlement are kept. Calm and hazardous contract variants are not implemented yet; this rule is the shared interruption behaviour both will use.

### Facade recollection in the training HUD

Each target has a 2 × 2 panel diagram. Facing the panels from the south, west is left and height increases upward. Solid squares have qualified observations. Hollow squares still need coverage. In the 3D view, projected panel cell outlines match covered (green) vs gap (amber) cells and an amber wireframe marks the server-defined virtual obstruction. Per-panel labels diagnose triangulation status (`Need 2nd view`, `Move 1+ m apart`, `More parallax`, `Ray mismatch`, or `3D ready`), and `/gsastatus` includes each missing feature's diagnostic. The coverage gate uses the combined area across the three panels.

QC uses separate synthetic checkpoints 0.03 m above the three panel centers, following the Gate B replay. Correct reconstruction of the ideal centers gives a 0.030 m 3D RMSE against those check observations. The acceptance limit is 0.10 m.

To exercise the field sequence in a client, start a **new** training contract while logged in, on flat open ground with room to drive east. Use the anchor offsets in the HUD. The target centers are 12 m north of the anchor.

1. Drive an automobile east about 10 m north of the anchor, with its left-mounted camera facing the panels. Use the standard lens and make a slow pass from 9 m west to 9 m east, taking manual captures about every 1.5 m. In the flat synthetic test, this reconstructs all three centers while leaving both upper cells on each panel hollow. F6 shows 6/12 m² and F10 refuses delivery.
2. Reconnect and press F5 to restore. Check that the same gaps remain. Make a wider eastbound pass near the anchor's northing. Enable distance capture with K shortly before crossing the anchor. Inspect the panel diagrams and QC again.
3. After approval, press F10, reconnect, restore, and try delivery again. The training ledger should still contain 400 Coords.

The automated resource test drives the server handlers with simulated positions, a clock and an in-memory MTA account. It also checks client drawing calls for the missing upper cells. The route and expected results above still need confirmation in an MTA client, where vehicle attitude, road height, input timing and account storage can affect the experience.

If the 120-observation log fills before QC passes, type `/gsarecollect` in chat for the reset prompt. `/gsarecollect confirm` clears observations from the unfinished survey and stops automatic capture. The training area and selected lens carry over to the new pass.

To move the training targets to your current location (or start a fresh practice pass after delivery), type `/gsanew confirm` in chat. Your selected lens and 400-Coords training ledger carry over, and the ledger pays 400 Coords at most once per account.

### Choosing a lens on a facade pass

Press **L** (default binding) or use `/gsalens` during an active contract to switch between two synthetic pinhole calibrations. Manual and automatic exposures use the selected lens. You can change lenses between viewpoints and process both sets of observations together.

| Lens (revision) | Image | Focal length in pixels | Horizontal field of view |
| --- | --- | --- | --- |
| Standard (`standard-v1`) | 320 × 240 | 160 | 90° |
| Wide (`wide-v1`) | 320 × 240 | 120 | about 106° |

Both calibrations have principal point (160, 120), zero radial distortion and a 1/125 s exposure. The wide lens fits more of a nearby panel into the image. Features of the same angular size span fewer pixels near the center. To compare them, repeat the close pass above at the same road offset with the wide lens. The automated vehicle trace covers 6/12 m² with standard alone and 12/12 m² after adding the wide pass.

Each new observation references its versioned intrinsics and records the platform, ideal pose source, exposure duration, and server sample time in milliseconds. All features from one exposure share that sample time. The clock is server uptime modulo 2³² ms and has no absolute epoch across restarts. The saved lens selection governs future shots. Reconstruction reads each observation's own calibration, including after reconnecting. Earlier saves retain their original standard-camera geometry and any missing historical metadata stays unknown.

### Vehicle attitude on sloped and banked passes

The bicycle and car mounts follow the server-reported vehicle attitude. Pitch and bank rotate the camera offset as well as its viewing direction. Projection, coverage sampling and translational image blur use that orientation. Each vehicle observation saves its camera-to-ENU quaternion in xyzw order. Reconstruction uses the orientation saved at exposure time. Earlier observations replay with their recorded heading, or the original north-facing default.

A hard vehicle collision (`onVehicleDamage` loss ≥ 60) shifts the server-only physical vehicle mount relative to the estimated calibration. The HUD warns `Mount disturbed. Stop and type /gsacalibrate.` and private training feedback credits [Arnaldo's workshop advice](https://github.com/kauevestena/gsa-spec/blob/2bc67c2f1f7b94f345b3a89b139a549588d1bc78/specs/gameplay.md#L17) from the [original campaign cue](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Missions/Campaign/Act1ClosureAndFullCampaignScripts.cs#L662). Stopping the vehicle in the training area and running `/gsacalibrate` solves updated spatial extrinsics against synthetic check planes, increments the mount revision, and preserves calibration isolation from the client.

The server requests the explicit Z-X-Y rotation order. At zero rotation the vehicle axes are right, forward and up. The sensor axes are right, down and forward, and the mount looks to the vehicle's left. The full attitude is still an ideal teaching pose. Integrated navigation and angular-rate blur remain future work.

For an in-client check, start the facade contract near sloped ground, acquire one view on level ground and a second view on the slope with the left-mounted camera facing the same panels. Inspect coverage and reconstruction, reconnect and compare QC. Headless tests exercise fixed rotations and simulated vehicle poses; this field procedure still needs an actual MTA run.

### Fleet (Gate F groundwork)

An approved facade delivery records stars (1 for approved, 2 when independent RMSE is within 0.05 m) and pays 400 Coords once into a per-account fleet ledger (`gsa.fleet.v1`). `/gsafleet` lists owned platforms, balance and best stars; `/gsabuy <platform>` buys a platform whose quality and funds requirements are met. Prices and tiers are engine-local teaching values. Platforms are not yet restricted in acquisition, and there are no non-facade products to unlock the later tiers.

Try `/gsatunnelpractice pooled`, `relative`, `sparse`, and `boundary` to compare the original tunnel’s independent plate and adjacent-height checks. These are [published synthetic vertical-QC examples](https://github.com/kauevestena/gsa-spec/blob/37290f938c5739dbeb6516455595b16559c3914b/fixtures/hist-06-vertical-qc/0.1.0/inputs.json), not a playable tunnel, upload, coverage approval, portal measurement or campaign award.
Try `/gsatunnelreview west-gap`, `east-gap`, or `repeat-west` to compare original Office rework decisions on synthetic protected examples. Two surveys with the same coverage and density can need different 20 m sections; recording the west stop twice requires an east stop, not a new road sweep. This does not inspect a player survey or award campaign progress.
Try `/gsatunnelstop early`, `fresh`, or `late` to see why standing at the mouth is not enough. The original two-second stationary update must actually apply, and the captured slice must be within 61 ms of it; the example makes no observation of a player.
Use `/gsatunnelwalk start` outdoors on clear ground to place two private orange radar marks at the original portal separation, 248 m apart along map +X at the same height, and the blue offload reference at the midpoint. Use `/gsatunnelwalk status` for 3D approach distances to all three marks and `/gsatunnelwalk stop` to remove the marks. Strictly under 2 m is inside a portal area; position alone records no zero-velocity update. The blue marker is neither a portal stop nor an actual upload. This placement is not a surveyed road or the native tunnel. As the driver on clear, level ground, use `/gsatunnelwalk align` instead to place the same practice layout along your current heading. The heading is fixed at setup and does not follow steering. This does not check whether you chose a clear road. As the driver, use `/gsatunnelwalk guide` for distance from the west mark, left/right and height offset, and ground versus signed along-course speed. The original field guide suggests about 3 m/s; match the cue without treating it as an acceptance threshold. These are practice measurements from the vehicle, not instrument or Office evidence.
As the driver, stop inside either practice portal and use `/gsatunnelwalk park`. The server samples the same vehicle for two seconds; motion, a gap in sampling, or changing drivers interrupts the exercise. Status remembers each completed orange-portal rehearsal separately until you end or restart the exercise. A blue-marker visit does not count. This is a standstill rehearsal only, not instrument evidence or campaign credit.

**Harbor Tunnel map authoring.** From the repository root, run `mkdir -p /tmp/gsa-tunnel-mesh && lua tools/export_tunnel_course.lua resources/gsa /tmp/gsa-tunnel-mesh`. The tool exports a colored visual OBJ/MTL and a separate vehicle-collision OBJ. Both are in metres (local east, north, up); place the origin at the west orange reference at vehicle-reference height, 0.425 m above the deck. The 200 m roof starts 24 m after that stop, the blue offload reference is at 124 m, and the opposite orange stop is at 248 m. The exported deck's 12 m runout beyond each stop is an MTA authoring margin, not a survey gate. The mesh preserves three original check-plate heights but excludes the plates, painted marks and lights from vehicle collision. This tool does not install native MTA models or start a playable mission.

**Optional native model kit.** `resources/gsa_harbor_tunnel` contains the original DFF/COL assets. Starting this separate resource alone changes nothing. A private course adapter can call the client export `mountHarborTunnel(wx, wy, wz, eastX, eastY, dimension)` after the local player enters its assigned nonzero outdoor dimension; the placement is the west reference, not the mesh pivot. The mesh pivot is 124 m east of that point. `unmountHarborTunnel()` removes the local object and allocation. The adapter must load the kit separately on each participating client; do not send or rely on temporary model IDs across the network. This is not a playable mission or a client-verified map. No proprietary art is included.

To rebuild, export the OBJ files as above, then run `python tools/build_tunnel_models.py --dragonff /path/to/DragonFF --obj-directory /tmp/gsa-tunnel-mesh --output resources/gsa_harbor_tunnel/assets`. The generator pins [DragonFF](https://github.com/Parik27/DragonFF) and uses its standalone writers without adding a runtime dependency. The client kit follows MTA's [dynamic model lifecycle](https://wiki.multitheftauto.com/wiki/EngineRequestModel) and [collision-before-model loading order](https://wiki.multitheftauto.com/wiki/EngineReplaceCOL).

**Private Harbor walk check.** On a disposable MTA test server, install and start the separate `gsa_harbor_preview` resource alongside the model kit. Grant `command.gsaharborpreview` to the test account only. On foot outdoors, use `/gsaharborpreview start`; the server stages you in a reserved dimension and releases movement only after your client finds the expected deck, side wall and roof on the generated object. Walk from the first orange mark through the roof toward the east stop; the blue position is the offload reference, not a stop. From the west approach, use `/gsaharborpreview drive` to stage one van, then enter normally as its driver. Use `/gsaharborpreview guide` from its driver seat for signed distances to the original orange stops and the blue offload reference, plus current ground speed. The guide reports the van position only; it does not verify a standstill or a scan. Optional `/gsaharborpreview probe` summarizes the engine’s ground-contact flag and sample gaps for about two seconds. At the end, the same driver’s client checks whether the expected tunnel deck is below the van’s center and, when supported by the client, displays the separately reported wheel-contact count. These are snapshots for debugging, not proof of continuous contact or a survey standstill. Use `/gsaharborpreview park` at each orange mark to rehearse holding the van still for two seconds. The preview reports west/east practice locally, never a real survey stop. The blue offload reference does not count. The van is removed on exit from the preview. Use `/gsaharborpreview stop` to return. Loading failure returns you automatically. Do not deploy this experimental check on a live campaign server. It has no survey capture, scoring, payout or saved progression. Automated tests exercise the client and server state machines with scripted collision checks; an actual MTA client play-through is still required.

The capture-side authored-site frame maps a fixed MTA tunnel placement into the original ENU and heading convention before virtual sensors sample it. Independent rotated placements produce the same simulated raw ranges and measured LiDAR slice in the fixture, and the original Office decoder reconstructs the same points without seeing the world placement. This frame is not a placement, a station calibration, or an Office pose input, and is not yet connected to a native survey command.

The separate grounded-pose fixture preserves the original car reference: the [terrain sampler](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/Visuals/GsaCityLandmarksBuilder.cs#L22-L47) and [vehicle pose](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/SaoDatumCityScene.cs#L1090-L1101) use 100 m here, not the 99.575 m mesh deck or the native van's body-center height. An independently grounded sample is required before this adapter can generate simulated observations. Being grounded is not standstill evidence, and this path is not connected to the test van or any player-facing recorder.

The [native tick-window adapter](resources/gsa/core/tunnel_tick_window.lua) keeps the original 60 Hz logical clock separate from irregular native callbacks. It marks unbracketed intervals as skipped and never creates IMU samples or standstill evidence. It is tested offline and is not wired into the private van or survey recorder. The separate [grounded pose bracket](resources/gsa/core/tunnel_ground_bracket.lua) prepares estimated ENU poses only between trusted grounded endpoints on one authored track. An ungrounded or unbracketed interval produces nothing. It does not infer continuous road contact, create an IMU sample, or approve a survey stop.

The [full recorded HIST-06 replay](tests/tunnel_full_route.lua) drives a synthetic 60 Hz traversal along the original 200 m tunnel and its portal approaches. It uses the ported navigation updates, measured pulse simulation, authored survey surfaces, chunked transfer and same-view Office checks. The replay reconstructs unchanged packets using their original batch IDs, independently confirming each committed receipt with an in-memory campaign adapter. A durable west scan without campaign confirmation leaves the road gap; retrying the same receipt closes it. Withholding confirmation of the east stop leaves full coverage and both vertical checks intact, but still blocks acceptance. This offline fixture does not implement native driving, native persistence or settlement.

HIST-06 raw capture can use the [server buffer](resources/gsa/core/tunnel_buffer.lua) with the original 48,000
pending and 160,000 total-return ceilings, and one vehicle storage unit per
started 1,000 pending returns. The buffer preserves each physical capture tick
and owns independent raw snapshots; pending data remains outside
Office processing and can be discarded on vehicle loss. The full tunnel replay uses this buffer and runs the transfer coordinator
against a mock store and a separate campaign boundary. Account persistence, verified unload, and native client acquisition
are not implemented by the buffer.
The [original buffer](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityLidarCapture.cs)
clears pending storage only after [atomic offload at an eligible unload point](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityFactionHazards.cs#L291-L341);
the buffer does not bypass that boundary.

The [HIST-06 offload protocol](resources/gsa/core/tunnel_offload.lua)
separates authoritative unload/contract eligibility, staged custody, and
verified committed readback. It retains the pending buffer on failed writes
or mismatched bytes, and a retry of the same batch is safe when a successful
commit had an uncertain acknowledgement; new captures wait for that same-ID
retry. The protocol takes a store adapter;
it does not open an account database or mark campaign protection. Office
still independently requires machine protection and the committed manifest.

[Chunk preparation](resources/gsa/core/tunnel_chunks.lua) encodes the same
raw artifact bytes a few returns at a time, with a ceiling of 32 KiB per
output chunk. A separate ordered manifest binds each chunk's size and
checksum. It does not replace the legacy whole-payload hash or make staged
bytes eligible for Office review. The full recorded route proves exact canonical byte equality before Office
reconstruction. The mock store retains staged and committed receipts
separately, and the Office view still requires independent protection. Opening
a production store and committing a batch over multiple ticks remain separate.

The [native chunk store](resources/gsa/server/tunnel_chunk_store.lua) uses an
isolated SQLite database and completion callbacks. Staged rows are immutable;
a duplicate ordinal must contain the exact same authenticated bytes. A
single committed manifest makes all ordered chunks visible together. Both
manifest and chunk reads verify recorded checksums. This is a storage
adapter only, not an account or vehicle unload command. The existing
campaign machine still has to confirm protection independently.

The ordinary CI suite runs a disk-backed replay against the same SQL text.
The optional [native probe](tests/tunnel_chunk_store_native.lua) is not
loaded by the resource. To repeat it, use a fresh disposable MTA server
bound only to loopback with HTTP disabled. Add the probe after the core
and storage scripts in the disposable resource, substituting its
`__PHASE__` marker with `stage`, `commit`, then `restore`, and restart
the same disposable server/data directory between runs. Never load the
probe on a live server or reuse a live player database.

The [async transfer coordinator](resources/gsa/core/tunnel_async_transfer.lua)
joins a vehicle-side buffer lease to that store. It schedules bounded work
rather than holding the server thread, and releases pending storage only
after both the committed bytes and the independent campaign acknowledgement
agree. If confirmation is interrupted, the same batch ID can be retried.
Callbacks from a lost vehicle cannot release a newer vehicle's buffer.
For now the coordinator takes an injected server unload predicate and
campaign persistence callback; it does not register a live input or unlock.

The HIST-05 [intermediate bus-stop inventory](resources/gsa/core/bus_inventory.lua)
checks the six original stop IDs, the open-window panoramic image fraction,
privacy and format on the full selected sweep, and at least three
independent absolute checks (6 m RMSE limit). Distinct stop-bearing faces
from 10:00 inclusive to 16:00 exclusive count toward the fraction. This is
the [original intermediate Office test](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Engine/World/CityContractDelivery.cs#L52-L59),
not the full corridor product, payout or entry to HIST-06. Original
[shared fixture](https://github.com/kauevestena/gsa-spec/tree/501ec0b77d10c31a184b8b5123e69fd29ccef047/fixtures/hist-05-intermediate-face-scope/0.1.0)
outcomes can be replayed through the same scope function. Inputs are already
reviewed evidence; no native acquisition or unlock is added.

The separate [bus-stop reference simulation](resources/gsa/core/bus_reference_sweep.lua)
can report daylight technical diagnostics when all six faces have explicit
sun-angle, base-clipping and lens-obstruction inputs. It follows the original
[exposure evaluator](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/src/Gsa.Core/Sensors/Camera/CameraExposureMetrics.cs)
and preserves stop observations on failed faces. It does not assess privacy
or format, submit the inventory, or place a playable mission in the world.



### Gimbalina’s Park Sprint: closed-course diagram

On a private MTA session, run `/gsaparkpreview` while on foot. This client-local
rehearsal uses the original bicycle controls and the five lines on a top-down
diagram: W/S to pedal or reverse, A/D to steer, Space to brake, R to restart and
Backspace to close. The arrow shows your heading, while the next-line readout
shows how far along and to which side you are. Neither readout is a scored
crossing. The clock starts only at the start line. Pass through the
other four lines in order while keeping both residual head angles within 5°
on at least 95% of the timed steps. The head readout shows the latest modeled
angles separately from the running percentage. After a missed gate, the
readout shows how far the line crossing was outside the north or south edge
of the 2.05 m half-width. The south-side labels are promenade signs, not gates.

A qualifying run can update your local bicycle practice best. A tie, a slower
finish, or a faster failed attempt will not replace it. The record stays
separate from career progress and pays no Coords, matching the
[original quick-start cases](https://github.com/kauevestena/gsa-spec/blob/74cb8e09bd0d2484a7b089583e859834977017c2/fixtures/park-sprint-records/0.1.0/cases.json).
The [original city activity](https://github.com/kauevestena/gsa-spec/blob/ca51809c9ff89ecb4bf89b459c2ca586fdabb8ac/specs/gimbalina-park-sprint.md#best-time-and-the-separate-activity-reward)
could award 100 Coords for a qualifying finish even when it was slower than
the best. The MTA preview does not implement that city reward.

The diagram does not move your character or place a physical park in GTA.
It pauses input while other MTA windows are active and clears held inputs on
focus changes. Use it away from live traffic; the surrounding game world is
not paused. Lua tests use mock client input, drawing and file calls; the
isolated native server check loads the resource without a player. These
checks are not a live client playthrough.

The unplaced Park Sprint art can be generated with the same pinned layout and
replay JSON files as the CI checks above:

```sh
python tools/export_park_markings.py --layout /path/to/layout.json \
  --replay /path/to/cases.json --output /tmp/gsa-park-source
python tools/build_park_markings_model.py --layout /path/to/layout.json \
  --replay /path/to/cases.json --dragonff /path/to/DragonFF \
  --output /tmp/gsa-park-native
```

The first command writes OBJ/MTL and local gate-label coordinates; the second
also builds a visual-only DFF with its origin 100 m east of the start. No
collision model, GTA world position, or runtime resource is generated by
that command. The local vertical offsets are relative to the original course, not the GTA ground.
The build verifies the native model round-trip against its source geometry.

#### Optional private art placement

The separate `gsa_park_course` client kit loads the original untextured visual
model only when explicitly mounted. Nothing mounts at resource startup, and
there is no default GTA placement. An operator in a nonzero outdoor dimension
can supply native XYZ coordinates for the authored start, actual finish
(E 200 m, N −1.4 m), and a separate control 4 m north of start. All three are
at the **original course reference height**, not at road level. The kit
samples already streamed world geometry at 24 positions before allocation;
missing, high, or low floor samples do not mount. A failed sampled fit returns
`nil, 'unverified_course_ground', report`; the report lists failed sample
indices, reasons and target XYZ for local diagnosis. Passing those samples
does not assert that the terrain between them is clear.

The model uses a local allocated object ID with collision disabled and leaves
the regular Park Sprint diagram, physics, progress and rewards alone.
Dimension/interior changes or resource shutdown remove it. Local API mocks
cover the mounting and cleanup paths; a real MTA client and a surveyed private
site are still needed to assess placement and rendering.

Use `/gsageopedia dmi-zupt en` or `pt` to read the [original DMI and zero-velocity article](https://github.com/kauevestena/gsa-spec/blob/8c360b327918d65c30bf0da68dbd4a8d31b2cb48/fixtures/geopedia-dmi-zupt/0.1.0/catalog.json). A visually stopped vehicle alone is not enough. The article does not log a portal stop, change equipment, or approve a survey.

Use `/gsageopedia drift en` or `pt` for the [original Geopédia article on trajectory drift](https://github.com/kauevestena/gsa-spec/blob/9f58ba76e0b5c0c4035b175f4d5d0b29f430a3a8/fixtures/geopedia-trajectory-drift/0.1.0/catalog.json). It distinguishes navigation uncertainty from measured error and does not open or approve a survey.

Use `/gsageopedia navigation-map en` or `pt` for the [original navigation display reference](https://github.com/kauevestena/gsa-spec/blob/4e79cf1122fc8cfb3922fbbf661b3880f99adb97/specs/original-navigation-overlay.md). It explains the vehicle marker, estimated trail, uncertainty and hide/reload behavior without creating a live map or changing saved observations.

Use `/gsageopedia navigation-start en` or `pt` for the [original startup example](https://github.com/kauevestena/gsa-spec/blob/d1ced6a5fb94e9698e5e394b20a51bccc763395d/specs/original-navigation-initialization.md). Compare a missing heading, one observed position, a prior fix exactly 1.00 s old, and a stale 1.01 s fix. The example does not run live navigation or change RTK or campaign progress.

Use `/gsageopedia dispatch-phone en` or `pt` to read [São Datum’s original dispatch payphone text](https://github.com/kauevestena/gsa-spec/blob/7ad8f9fcfbe35b7c8746f16bc4850d9aa19d7585/fixtures/dispatch-payphone/0.1.0/catalog.json). The archived keys and offers are not live MTA actions.

Use `/gsageopedia lidar-occlusion en` or `pt` for the [original LiDAR field note](https://github.com/kauevestena/gsa-spec/blob/9441cd2fa255d2ccaa761ce809d17911b1c8e8b7/fixtures/geopedia-lidar-occlusion/0.1.0/catalog.json). A different line of sight can fill an observation gap; point density and a rendered preview cannot certify coverage. Reading it does not record a pass or approve a survey.

Use `/gsageopedia camera-bench en` or `pt` for the [original bilingual camera-calibration article](https://github.com/kauevestena/gsa-spec/blob/9fa79ddf422a844d9d98b12f2a7b71f26b02e5e6/fixtures/geopedia-camera-calibration/0.1.0/catalog.json). It shows why a low error on the fitting poses does not replace a reserved test pose, and why 1.20 pixels of error on each image axis is 1.697 pixels in 2D. Reading the article does not adjust calibration or approve any survey.

Use `/gsageopedia lidar-returns en` or `pt` for the [original bilingual LiDAR multiple-returns lesson](https://github.com/kauevestena/gsa-spec/blob/51cd9214548976a5b76fb6892a21ac54dd0700eb/fixtures/geopedia-lidar-returns/0.1.0/catalog.json). It illustrates how one pulse can record two vegetation surfaces and the ground, without running a scanner or certifying a point cloud.

Use `/gsageopedia lidar-preview en` or `pt` for the [original city tablet diagnostic](https://github.com/kauevestena/gsa-spec/blob/cd0e28f260317f8e15251ac35e2f8927906320d6/specs/original-lidar-preview-diagnostic.md). It distinguishes scheduled primary rays from retained preview points. The command does not start acquisition, adjust calibration, calculate density, or change approval.

Use `/gsageopedia gnss-base en` or `pt` for the [original Base, DGNSS, RTK and PPK reference](https://github.com/kauevestena/gsa-spec/blob/bd9740c57836a935c9788ad9cc6d739f41b11048/fixtures/geopedia-base-rtk-ppk/0.1.0/catalog.json). The shared timer is described separately; reading the lesson does not install a base or enable live GNSS.

Use `/gsageopedia lever-arm en` or `pt` for the [original bilingual lever-arm lesson](https://github.com/kauevestena/gsa-spec/blob/c78bfb4c3541291ce0b959bcd88c0e09107ab202/fixtures/geopedia-lever-arm/0.1.0/catalog.json). In the worked example, a turn rotates the map direction of the error without changing its size. It does not adjust the physical or estimated mount.

Use `/gsageopedia imu-ins en` or `pt` for the [original bilingual inertial-navigation reference](https://github.com/kauevestena/gsa-spec/blob/94ad0d19bdf9dc92d300d0806f31f43a06657310/fixtures/geopedia-imu-ins/0.1.0/catalog.json). The separate worked example shows how a constant uncorrected gyro bias accumulates yaw error. This does not create a navigation observation or approve a survey.

Use `/gsageopedia boresight en` or `pt` to read the [original bilingual mounting-orientation reference](https://github.com/kauevestena/gsa-spec/blob/8ecced837711adbb62cffdb125805215fb6a6bc6/fixtures/geopedia-boresight/0.1.0/catalog.json). The prepared plane example is read-only: it does not calibrate sensors, change mounts, or approve a survey.

Use `/gsageopedia rmse en` or `pt` for the [original independent-check reference](https://github.com/kauevestena/gsa-spec/blob/7029bd32a8940603c748a55ddebd6f3d92a7c8f3/fixtures/geopedia-rmse/0.1.0/catalog.json). It distinguishes 3D absolute error, relative agreement, and insufficient independent evidence. Reading the examples does not qualify or approve a survey.

Use `/gsageopedia privacy en` or `pt` for the [original Geopédia privacy reference](https://github.com/kauevestena/gsa-spec/blob/c12d3bc182a316015db1ed6a2a6f4c6c8d34ef6c/fixtures/geopedia-privacy/0.1.0/catalog.json). A synthetic thumbnail shows two authorized redactions on a derived copy while the raw capture stays unchanged. This is a read-only lesson, not a masking or delivery command.

Use `/gsageopedia exposure en` or `pt` for the [original Geopédia exposure reference](https://github.com/kauevestena/gsa/blob/bb4b6fc15fde66c893e6b1059a47b3425388e0f4/game/localization/en_US.po#L410-L420). The prepared facade example compares 3.20 px and 0.32 px of translational blur without changing sensors, captures, deliverables or mission rules.

Use `/gsageopedia frame-height-note en` or `pt` for the [original paired local-frame and height notes](https://github.com/kauevestena/gsa-spec/blob/b61547b1b50a52ae3d342601f911d8602dc78eec/fixtures/geopedia-height-frame/0.1.0/catalog.json). Two fictional observations can share a local upward offset and still have different orthometric heights; the existing `frame` and `heights` numeric exercises are unchanged.

Use `/gsageopedia overlap-note en` or `pt` for the [original consecutive-frame overlap article](https://github.com/kauevestena/gsa-spec/blob/3d03aefcb4dfbf6c9a2dde9dfada5cfd711593e0/fixtures/geopedia-overlap/0.1.0/catalog.json). The example divides by the larger footprint and distinguishes measured zero from missing geometry. The existing speed exercise, surveys, and acceptance rules are unchanged.

Use `/gsageopedia coverage-note en` or `pt` for the [original field-coverage and Office QC article](https://github.com/kauevestena/gsa-spec/blob/362688ddf0b91793d7d647c21621bc6c10ff5ec2/fixtures/geopedia-field-coverage/0.1.0/catalog.json). The existing HIST-01 fixture passes its area requirement but is still missing a required facade; the lesson changes neither the field display nor Office acceptance.

Use `/gsageopedia checks-note en` or `pt` for the [original control and checks article](https://github.com/kauevestena/gsa-spec/blob/1cf0f3b75ef1f95f98286aed526d93a46ef224ed/fixtures/geopedia-control-check/0.1.0/catalog.json). The existing checks command and mission gates remain unchanged.

Use `/gsageopedia territory-meter en` or `pt` for the [original territory meter article](https://github.com/kauevestena/gsa-spec/blob/f249be07f967e7cbe658d96ce0b163fd88c2bf1f/fixtures/geopedia-territory-meter/0.1.0/catalog.json). It explains the display and Calm City without starting an encounter or changing survey permission.

Use `/gsageopedia dgnss-sky en` or `pt` for the [original GNSS sky and rental-base article](https://github.com/kauevestena/gsa-spec/blob/d0b925ee7b9678f069dd5a62b99b107360f0fdca/fixtures/geopedia-sky-dgnss/0.1.0/catalog.json). This read-only lesson does not rent a base, supply corrections, or change the shared RTK timer.
