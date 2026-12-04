# GSA for Multi Theft Auto

Mobile Mapping Systems game adapted from original [GSA](https://github.com/kauevestena/gsa). The primary loop is mobile acquisition, processing, product QC, delivery and fleet progression. The existing portable RTK training is supporting infrastructure. See the merged [MMS direction](https://github.com/kauevestena/gsa-spec/pull/2).

Initial scientific foundation for [GSA specification 0.1.0](https://github.com/kauevestena/gsa-spec/tree/5a3f646dd489666b2a5487926e3a649dde3ef373). This repository contains original Lua code and shared JSON content only. MTA and a compatible, legally obtained GTA San Andreas installation are supplied separately. No proprietary assets are distributed.

## Setup guide

A step-by-step installation and first-playtest tutorial for Windows and Debian-based Linux is in [docs/index.html](docs/index.html). It is a self-contained static page ready for GitHub Pages: in the repository settings choose **Pages → Deploy from a branch → `main` / `/docs`**.

## Layout

- resources/gsa/core: pure Lua 5.1-compatible services, used by the headless runner and MTA server.
- resources/gsa/server: MTA integration boundary, resource startup and position diagnostic.
- resources/gsa/client: client entry point (presentation only).
- tests: deterministic adapter, including file-backed save/reload.
- tools: pinned-spec verification and result generation. `tools/install-server-linux.sh [DIR]` installs or updates a local MTA Linux x64 server (official server, base configuration and default resources) with this resource enabled.

## Numerical conformance

```sh
git clone https://github.com/kauevestena/gsa-spec.git ../gsa-spec
git -C ../gsa-spec checkout "$(cat SPEC_REVISION)"
python3 -m pip install -r ../gsa-spec/requirements.txt
python3 tools/conformance.py --spec ../gsa-spec --lua lua5.1 --output results.json
```

The driver checks the spec commit and runs the actual Lua services against the 13 control-survey fixtures (0.1.0) and the 17 shared camera cases (MMS Gate A, 0.2.0). The respective spec checkers verify results.json and camera-results.json. Use --output and --camera-output to select distinct destinations. CI archives both files per interpreter. Expected results never enter the Lua runner. Runtime identifies the headless Lua interpreter, not an MTA build. CI runs on Lua 5.1 and 5.4.

## MTA smoke test (manual; not yet executed)

Copy resources/gsa into the server's mods/deathmatch/resources directory (or on Linux run `tools/install-server-linux.sh`); in the server console run refresh and start gsa. Connect with a compatible MTA client. Verify resource startup without script errors and use /gsaenu in chat to report the player's current ENU and distinct orthometric height. MTA local XYZ maps to east/north/up at one unit per metre, with datum origin removed before engine conversion. Engine float precision, map mapping and streaming remain to be validated in an actual client.

The control-survey foundation is **not integrated into a playable RTK mission yet**. The core accepts semantic observations, but actual safe-zone/sunlight/sky observations, player interactions, hazard actors, paused simulation clock, server session ownership, production acquisition, persistence integration and UI are subsequent work. The fixture synthesizes observations outside the estimator and exercises the same pure services, including save encoding and decoding. No carrier-phase solver or real GNSS is claimed.

## Synthetic MMS training (engine smoke pending)

Start in an open flat area with a logged-in MTA account. Press F5 to start or restore, C to capture, move at least two metres east or west, and capture again. The survey HUD shows target markers, capture counts, reconstructed features, QC and position offset. F6 requests QC; F10 delivers; F4 toggles the HUD; /gsahelp lists the keys currently bound. Every key is a named command (`gsa_start`, `gsa_capture`, `gsa_lens`, `gsa_qc`, `gsa_deliver`, `gsa_auto`, `gsa_hud`) and can be rebound in MTA Settings > Binds; the HUD shows the bound key. The defaults avoid MTA's console (F8) and the stock `play` gamemode keys (freeroam F1/F2/J, radio F3, scoreboard settings F7, help manager F9, handling editor B). Chat commands remain available. /gsastatus reports reconstructed features, missing features, independent synthetic RMSE and the training ledger. /gsadeliver commits 400 Coords once if QC passes. Leave and reconnect, then /gsastart and /gsadeliver to check idempotency. Guests can experiment but cannot settle durably. The resource does not award GTA money.

This is an interactive HUD teaching increment using three virtual features north of the starting position, an explicitly ideal pose, north-facing handheld or side-looking vehicle-mounted synthetic camera and separate feature completeness and sampled synthetic surface coverage. Bicycle (BMX) and automobile driver platforms use fixed teaching lever arms, side-looking mounts that follow vehicle roll, pitch and yaw and a 5 Hz sampled distance trigger (K or /gsaauto). Capture spacing is 2 m handheld/bicycle and 3 m car. Manual capture remains available. Drive east past virtual targets to the north; reverse direction to see how mounting changes coverage. The north-facing handheld camera stays level. No screenshots, authoritative GTA raycast occlusion, actual facade geometry, privacy processing or hazard simulation are implemented. World-projected markers represent virtual targets and can appear through geometry; they are not evidence of visibility. Within 80 m the client also draws each virtual panel as a 2 × 2 grid of 3D outlines (green covered, amber gap) with a short tick on the side it faces, virtual obstruction boxes in red and GNSS outage zones as a ground footprint with an overpass deck. These overlays are presentation only. New training sessions require at least 90% of the 12 m2 synthetic support area (three 2 x 2 m panels, four 1 m2 cells each). Each counted cell requires its center and all four corners to pass frustum, incidence, translational blur and server-defined virtual obstruction checks. Repeated observations do not inflate area. Older saved sessions retain feature-only QC; no migration invents coverage. Rejected exposures produce diagnostics rather than unusable submitted observations. A client-only view ray from the gameplay camera indicates possible GTA world obstruction; it never influences settlement. True GTA facade geometry, authoritative world visibility, full image qualification and playable evidence remain future work. Automatic capture is at the current sampled pose only; missed threshold crossings are not backfilled. Platform switches, teleports and sampling gaps reset distance. Account storage must be tested in MTA; no actual MTA runtime test has been performed.

Run lua5.1 tests/camera.lua resources/gsa, lua5.1 tests/facades.lua resources/gsa and lua5.1 tests/career.lua resources/gsa and lua5.1 tests/navigation.lua resources/gsa and lua5.1 tests/lidar.lua resources/gsa and lua5.1 tests/calibration.lua resources/gsa, plus tests/underpass.lua, tests/hazard.lua, tests/pavement.lua, tests/fog.lua and tests/ppk.lua (also Lua 5.4). The HUD boundary test runs with mocked MTA APIs and checks per-player snapshots, rejected spoofed requests, command/event throttling and lifecycle reset. CI retains the original pinned 13 shared fixtures. Local facade and HUD tests supplement shared camera conformance. The interactive Gate B facade contract still requires runtime playtesting.

### Contract board and career

Press **I** (`gsa_board`) to open the contract board. Arrow keys select a row; **F5** accepts the selected contract or buys the selected equipment. Chat equivalents: `/gsacontracts`, `/gsaaccept <id>`, `/gsabuy <item>`. `/gsacalm` switches between the hazardous and calm variants. `/gsabase` sets up the portable GNSS base on a PPK contract's survey mark.

| Contract | Site | Panels | Pays | Unlocked by |
| --- | --- | --- | --- | --- |
| `facade-training-01` | Anywhere | 3, facing south | 400 | — |
| `lsia-hangar-row` | Los Santos International | 4, facing south, one virtual fuel truck | 600 | training |
| `verdant-street-pair` | Verdant Meadows airstrip | 3 facing south + 3 facing north | 1200 | hangar row |
| `lva-terminal-frontage` | Las Venturas Airport | 6 tall panels, two virtual pillars | 1600 | street pair |
| `sfo-overpass-corridor` | San Fierro Airport | 6 panels, integrated navigation, 16 m virtual GNSS outage | 2000 | terminal frontage |
| `lsia-runway-profiles` | LS airport west runway | 12 panels on a street and a cross street, point-cloud product, car profiler | 2600 | overpass corridor |
| `verdant-calibration-field` | Verdant Meadows runway | 10 angled and tall control panels; the product is a profiler calibration | 500 | crossroads |
| `lva-sawtooth-frontage` | LV airport cargo apron | 12 angled facades, plane RMSE ≤ 0.03 m: needs the field calibration | 3200 | calibration field |
| `lsia-underpass-strips` | LS airport east runway | 10 angled facades, integrated trajectory, 40 m virtual GNSS outage, pose sigma ≤ 0.09 m, strip agreement ≤ 0.10 m | 3600 | sawtooth frontage |
| `lsia-apron-pavement` | LS airport south runway | 8 road squares, 5 with pits of 2.5–8 cm; the product is a defect inventory | 2400 | underpass |
| `sf-fog-warehouses` | San Fierro docks | 10 facades in dense fog (visibility 40 m), the 5 on the north side dark and wet | 2800 | pavement |
| `fc-ppk-storefronts` | Fort Carson main street | 8 storefronts with no correction network: autonomous live fixes, PPK against a base on the survey mark | 3400 | fog |

Equipment: bicycle camera mount (300 Coords), car roof camera mount (800), wide lens (500), GNSS/IMU/DMI navigation unit (900), roof LiDAR profiler (1500), portable GNSS base receiver (1200). Panels face any of the eight compass directions. Training lends every mount and lens; paid contracts accept exposures only from owned equipment. The handheld camera always faces north, so the two-sided street needs a vehicle mount and a pass in each direction. Close to the tall Las Venturas frontage the standard lens misses the upper cells.

Paid contracts start only within 40 m of their site (shown with a map blip); panels are placed relative to where the player starts, so site coordinates are approximate open ground and still need in-client confirmation. Each contract keeps its own saved observations (`gsa.contract.<id>.v1`; training keeps `gsa.facade.training.v1`), so switching contracts loses nothing. The career (`gsa.career.v1`) holds the active contract, one ledger entry per delivered contract and the purchase list. The Coords balance is derived from those (payments minus prices) and never stored. A delivery whose career save fails is credited again from the settled contract save at the next login. Tampered or inconsistent career saves are refused, not repaired. `tests/career.lua` checks the catalog, the ledger and that every contract can be completed with the equipment available at that point, even at the minimum settlement.

Settlement follows SCI-04. Each quantitative metric is normalised between its limit and an excellent value, clipped to [0, 1], and averaged into a quality margin q. Approved products earn `3 + floor(2q)` stars and `floor(base × (0.8 + 0.2q))` Coords. The pairs (limit → excellent) are:

- Camera products: RMSE 0.10 → 0.02 m, valid images 0.80 → 0.98, area coverage 0.90 → 0.98.
- Point clouds: coverage 0.90 → 1.00, mean density 1× → 2× the minimum, plane RMSE limit → 0.015 m, and where required strip agreement limit → 0.02 m.
- Calibration: held-out RMSE 0.02 → 0.01 m.
- Pavement: mean returns per square 1× → 2× the minimum, pit depth RMSE 0.01 → 0.003 m.

Predicates only gate approval. The HUD and `/gsastatus` show the quote before delivery, the board shows the stars earned, and the ledger stores payment and stars together. A payment that its star count cannot produce is refused on load. Settlements recorded before ratings existed carry no stars and must equal the base price. The facades compatibility fixture (coverage 0.94, valid 0.89, base 400: q = 0.5, 4 stars, 360 Coords) is reproduced by both the shared adapter and the career rule.

### Integrated navigation (Gate C, first slice)

`core/navigation.lua` is a six-state ENU position/velocity Kalman filter with acceleration input, Joseph-form updates, GNSS position fixes, wheel-speed (DMI) updates with slip-dependent variance, a non-holonomic constraint (no sideways or vertical wheel motion) and zero-velocity updates with explicit stationary eligibility. On contracts with `navigation='integrated'` the server runs it at 5 Hz from synthetic sensors derived from engine motion: 1 Hz RTK-grade GNSS fixes (2 cm horizontal, 3 cm vertical) that stop inside the contract's virtual outage zones, a gravity-compensated accelerometer with a per-session bias of up to about 1.5 mg plus white noise, and, on wheeled platforms, odometer speed with sideslip as the slip indicator. Process noise grows with abrupt changes in measured acceleration, and a sampling gap over 0.5 s reinitialises the filter from the next GNSS fix instead of trusting the extrapolation.

Exposures on these contracts record the **estimated** camera origin (`pose_source='integrated'`) and its 3D position sigma; acquisition still projects with the true pose. Attitude remains ideal and is labelled as such. Exposures are refused while the filter is initialising or when sigma exceeds the contract's limit (0.15 m), with a diagnostic. On foot inside the outage there is no wheel aiding and uncertainty soon blocks capture. Reconstruction now uses a weighted least-squares intersection of every qualified ray (weight 1/(sigma² + 0.02²)) once a valid pair proves a feature triangulable, so recollection always improves the estimate. Ideal-pose products are unchanged and remain exact. Not yet implemented: gyro attitude integration, bias states and shared Gate C fixtures (PPK is described below). The headless drive through the overpass gives an RMSE of 0.03–0.05 m across seeds.

### LiDAR profiler (Gate E, first slice)

`core/lidar.lua` models a car-roof transversal profiler: 360 beams at 1° in the sensor's left/up plane (body axes forward, left, up), 20 lines per second, 0.5–40 m range, 1 cm range noise, first return only, no return at grazing incidence (cos < 0.1) or when nothing is hit. It sees only the contract's virtual panels and obstruction boxes. Line *k* is due at t0 + 50k ms in physical time. The server polls at 5 Hz and scans every due line at the truth pose interpolated between the two surrounding samples (position linear, attitude slerp). A line in a sampling gap over 0.5 s is dropped and counted, never reconstructed. Results do not depend on polling rate: the test drives the same route at 5 Hz, 30 Hz and irregular polling and gets identical raw records.

The raw record (`gsa.contract.lsia-runway-profiles.v1`) holds the scheduled and dropped line counts, lines with returns as `{t, {beam, range_mm, intensity, return_number}}`, and the estimated trajectory sampled at 5 Hz (integer millimetres and quaternion components ×10⁶, plus sigma and pose source). Truth is never stored. Points are always regenerated from those records through the SCI-02 transform. QC uses separate panel reference geometry. Density is the number of distinct returns within 0.25 m of the panel plane in each 1 m² cell. A cell counts when it reaches the contract minimum (8 per m²), the product needs 90% of the 48 m² and a point-to-plane RMSE ≤ 0.05 m. Faster passes thin the cloud: 8 m/s gives about 18 returns/m², 16 m/s about 9 with gaps. A pass along the main street leaves the cross-street facades (which lie in the scan plane) empty. Storage is capped at 800 lines and 4000 returns, about 70 KB, because MTA documents no size limit for account data. `/gsadiscard` twice clears an unsettled record. The client draws a 150-point presentation subset; QC never reads it.

C toggles the profiler, which needs the profiler and a car mount you own. It stops, and saves, when you leave the car, die or change interior. Otherwise the record is saved every 2 s and on stopping. Not yet: multichannel scanners, materials, weather, multiple returns, intensity calibration and strip adjustment.

`/gsaexport` writes the current processed point cloud (with the calibration in use) as ASCII PLY to `exports/<contract>-<account>.ply` inside the resource folder on the server, replacing the previous export. Coordinates are MTA world metres to the millimetre. The header gives the offset to the SCI-02 map frame, the profiler and the calibration id. Each vertex also carries intensity, pass, sensor time, pose sigma, a `usable` flag that matches QC's pose-uncertainty exclusion and the return number (2 for a facade seen behind a fog droplet). The file opens in CloudCompare or any PLY reader. It is for analysis only: QC never reads it, and the export is refused while the profiler is running. The MTA file calls are guarded and failures are reported in chat, but they have not been run in a real server yet.

### Profiler calibration (Gate D, first slice)

Every profiler has a physical mounting that differs from nominal: roll 0.3°, pitch 0.4°, yaw 0.3°, a 5 cm forward lever-arm error and a 10 ms sensor-clock lag, with signs drawn per unit. That truth stays on the server (`gsa.truth.profiler.v1`); it is used only to generate returns and never appears in snapshots. Processing uses an estimated calibration (`core/calibration.lua`): nominal until the calibration field is delivered, then `field-v1`. Lateral and vertical lever arms are treated as surveyed.

Along-track errors move points along facades that face the road squarely, so the crossroads still passes with the nominal calibration. On angled facades they become plane residuals: the sawtooth frontage measures 0.05–0.15 m RMSE nominal and about 0.007 m calibrated.

The calibration field has ten control panels at two ranges, three heights and four orientations. Each profiler switch-on is a pass, recorded in the raw lines. Gauss-Newton with an analytic Jacobian fits roll, pitch, yaw, forward lever and time offset to point-to-plane residuals on every pass except the last, then re-associates and refines. The last pass is held out: its RMSE must be ≤ 0.02 m. Observability uses the eigen-decomposition of the normal matrix scaled by the acceptable 1σ per parameter (1, 1 and 0.5 mrad, 1 cm, 2 ms). Any direction with eigenvalue below 1 rejects the calibration and names the parameters involved. Passes all at one constant speed make a forward lever error and a time offset indistinguishable, and the HUD says *Cannot separate lever_forward / time_offset*.

The estimate is re-derived from the settled field record at login and never stored separately. Products record the `calibration_id` they were processed with, and delivery uses it. In `tests/calibration.lua` all 32 sign combinations recover within 3σ.

### Strip agreement under a GNSS outage

On the underpass contract the profiler is georeferenced with the integrated trajectory (`pose_source='integrated'`). The synthetic unit's measurement step (`N.sensor`, `N.sense`) lives in the navigation core, so the server and the headless tests run the same code. Inside the 40 m outage the filter's 3D sigma grows with time, from about 0.03 m to 0.09 m after 5 s and 0.125 m after 10 s, almost independent of the unit's bias. Each point carries the sigma interpolated from the trajectory. Returns from poses above the contract's 0.09 m are excluded from QC and reported as unusable.

Every line records its pass. For each panel seen by at least two passes with 30 or more returns each, the per-pass mean offset along the panel normal is computed. The spread (max − min) is a relative measure that needs no reference geometry. The product needs at least four overlapping panels, and an RMS spread over them of ≤ 0.10 m. Strip agreement is checked before absolute plane RMSE (≤ 0.07 m), because it is the more actionable message.

Together these make a speed window that does not depend on the unit's random bias. In `tests/underpass.lua`, two passes at 4 m/s lose the far side of the outage to drift. From 6 to 10 m/s they are approved: over 40 seeds the median spread is 0.03 m and the largest 0.08 m. At 11–12 m/s no pass leaves 30 returns on a panel, so there is nothing to compare. One pass alone has no overlap. A 0.20 m trajectory offset on the return pass spreads 0.15 m and is rejected.

### Pavement inspection (MMS-06)

The pavement contract turns the profiler's downward beams into a road-condition product. Eight 1.6 m squares are painted on two lanes, 1 m below the anchor (the standing player's position is the ped origin). Five hold a rectangular pit. A ray that enters a pit opening returns from its floor when the floor point is still inside the opening. Otherwise it would meet a pit wall, which is not modelled, so there is no return. Asphalt has reflectivity 0.25.

`core/pavement.lua` estimates each square from the georeferenced returns and the square outline only:

1. Fit a least-squares plane, refitted five times without returns more than 2 cm below it.
2. Average the residuals in 0.2 m cells. A cell is defective when its mean is more than 1.2 cm below the plane.
3. A square has a pit when at least three cells are defective. The depth is the median residual in those cells, refined to the returns deeper than half that first estimate, so that asphalt at the pit edge does not pull it up.

A square counts as sampled with at least 80 returns and scan lines no more than 0.25 m apart along track. Lines arrive at 20 Hz, so that means one pass at up to 5 m/s, or more passes. QC then compares the inventory with the reference pits: a missed pit, a false pit or a depth RMSE above 1 cm rejects the product. Players see only their own measured depths, never the references.

In `tests/pavement.lua` one 4 m/s pass finds all five pits (depth RMSE about 1 mm) and leaves the three sound squares sound; 8 m/s spaces lines 0.40 m apart. Two opposite passes at 8 m/s sample densely enough, but with the nominal calibration the 0.3° roll error tilts the road one way on each pass. The two surfaces then split and sound squares look pitted. With the calibration the same returns are approved.

### PPK with a portable base (MMS-03)

Out in Bone County there is no correction network. On `fc-ppk-storefronts` the rover's live fixes are autonomous: each carries a common-mode error (atmosphere, orbits, clocks), modelled as a fixed sum of sinusoids of the server clock with periods of 37–211 s. It reaches about 0.8 m east, 0.65 m north and 1.15 m up, and changes by less than 0.1 m per second. The live filter weights these fixes at 1.0 m horizontal and 1.5 m vertical, so its pose sigma stays well above the contract's 0.09 m. Every live return is unusable, and the live trajectory is about 0.8 m RMS off.

The fix is post-processing. Buy the portable GNSS base receiver and set it up on foot on the survey mark (`/gsabase` within 2 m of the cyan cross, 30 m west of where the contract starts). The base logs 1 Hz epochs from then until the session ends; its last epoch time is saved, so a server restart cannot make later epochs appear. On PPK contracts each trajectory sample also logs the raw navigation measurements of that 5 Hz step: accelerometer, wheel speed and slip, and the GNSS fix when one was taken.

`core/ppk.lua` reruns the filter on that log (`N.apply`, the same step the live filter uses; `N.sense` only synthesizes measurements). The vehicle axes come from the logged attitude. Each rover fix bracketed by two logged base epochs is corrected by the base's interpolated measured-minus-known offset and weighted at 0.03 m horizontal and 0.045 m vertical. Other fixes (before the base started, or after its last epoch) stay autonomous. A Rauch–Tung–Striebel pass then smooths each segment backwards. Nothing is drawn again: base noise is a fixed draw per base epoch, and the rerun reads the log only. PPK runs once the profiler is off, since it is post-processing; while scanning the HUD shows live QC. Delivery, `/gsastatus` and `/gsaexport` use the PPK trajectory. The PLY header gives the pose source as `integrated+ppk`.

`tests/ppk.lua` drives the contract with the live receiver. The live record is unusable (0.81 m RMS off truth). PPK with the base logging through the pass gives 0.025 m RMS and is approved, and smoothing lowers sigma on most samples. A base set up after the pass, or one whose log stopped before it, pairs nothing. A base set up between two passes corrects only the second. Reloads process identically, and tampered raw logs or base records are refused. Approximations: base and rover see the same common-mode error (short baseline, no ionospheric gradient), and the Fort Carson site coordinates still need checking in a real client.

### Fog and dark facades (MMS-05)

Every profiler return now has a signal budget: reflectivity × incidence cosine × range falloff (1/r² beyond 10 m) × two-way transmission exp(−2σr), where σ is the fog extinction coefficient (σ ≈ 3.9 / visibility). Below a detection threshold of 0.004 there is no return. Intensity stays 255 × signal, so clear-weather intensities are unchanged. Concrete facades have reflectivity 0.6; dark, wet facades 0.025. Fog also adds droplet echoes: per beam, a chance of 0.05·σ of a faint return 0.5–2 m from the sensor. A droplet in front of the target is recorded as return 1 and the target as return 2 on the same beam, so the facade is not lost; beyond the target the beam is blocked and there is no droplet echo. Restores refuse a return 2 that does not follow a nearer return 1 of the same beam. Droplet points lie on no facade, so QC never assigns them.

The San Fierro docks contract has σ = 0.1 per metre (visibility 40 m). Concrete is then visible to about 18 m instead of the dry 40 m, and dark facades only to about 9 m, and only when nearly square to them. The street is 20 m wide. A pass down the centre line records the concrete side and nothing from the dark side at any speed. A pass 2–5 m toward the dark side covers both. `tests/fog.lua` checks the signal budget against the scan, the clutter rate and its absence without noise or fog, and the contract outcome over several seeds. The client sets the engine fog distance to the contract visibility and restores it afterwards.

### Interruption

Dying interrupts acquisition. Automatic capture stops, new manual or automatic exposures are refused until the player respawns, and the HUD asks for a respawn. Observations committed before the interruption, the contract, lens selection and any settlement are kept.

### Calm and hazardous variants (PLAY-04)

The variant is a career setting (`calm` in `gsa.career.v1`; saves without it are hazardous), switched with `/gsacalm` and shown on the contract board. Both variants have the same objectives, panel geometry, QC, payments and unlocks. On the hazardous variant a contract may declare an exposed zone (east/north metres from the anchor), a hold time and a message. The first acquisition inside the zone (a manual exposure, an automatic capture or a running profiler) is interrupted: automatic capture and the profiler stop, and new acquisition is refused for the hold. The hazard then clears and does not return for that session. Observations committed before the interruption are kept. `core/hazard.lua` is a pure state machine; a clock that runs backwards ends a hold rather than extending it, and switching to calm during a hold ends it. The hangar row has a 10 s airport permit check in front of the doors, and the Verdant street a crop duster taxiing across the middle of the street. The client outlines the zone on the ground while the hazard is armed or holding, and the guide line shows the countdown. The calm variant draws nothing and never interrupts.

### Facade recollection in the training HUD

Each target has a 2 × 2 panel diagram. Facing the panels from the south, west is left and height increases upward. Solid squares have qualified observations. Hollow squares still need coverage. “3D ready” describes reconstruction of the feature at the center. The coverage gate uses the combined area across the three panels.

To exercise the field sequence in a client, start a **new** training contract while logged in, on flat open ground with room to drive east. Use the anchor offsets in the HUD. The target centers are 12 m north of the anchor.

1. Drive an automobile east about 10 m north of the anchor, with its left-mounted camera facing the panels. Use the standard lens and make a slow pass from 9 m west to 9 m east, taking manual captures about every 1.5 m. In the flat synthetic test, this reconstructs all three centers while leaving both upper cells on each panel hollow. F6 shows 6/12 m² and F10 refuses delivery.
2. Reconnect and press F5 to restore. Check that the same gaps remain. Make a wider eastbound pass near the anchor's northing. Enable distance capture with K shortly before crossing the anchor. Inspect the panel diagrams and QC again.
3. After approval, press F10, reconnect, restore, and try delivery again. The training ledger should still contain 400 Coords.

The automated resource test drives the server handlers with simulated positions, a clock and an in-memory MTA account. It also checks client drawing calls for the missing upper cells. The route and expected results above still need confirmation in an MTA client, where vehicle attitude, road height, input timing and account storage can affect the experience.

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

The server requests the explicit Z-X-Y rotation order. At zero rotation the vehicle axes are right, forward and up. The sensor axes are right, down and forward, and the mount looks to the vehicle's left. The full attitude is still an ideal teaching pose. Integrated navigation and angular-rate blur remain future work.

For an in-client check, start the facade contract near sloped ground, acquire one view on level ground and a second view on the slope with the left-mounted camera facing the same panels. Inspect coverage and reconstruction, reconnect and compare QC. Headless tests exercise fixed rotations and simulated vehicle poses; this field procedure still needs an actual MTA run.
