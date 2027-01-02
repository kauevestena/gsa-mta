#!/usr/bin/env python3
"""Run the pinned shared inputs against the actual resource Lua services."""
import argparse
import json
from hashlib import sha256
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]


def run(*cmd, **kwargs):
    return subprocess.run(cmd, check=True, text=True, **kwargs)


def thumbnail_mask_evidence(lua, resource, spec, revision, output):
    checker = str(spec / "tools/check_story_thumbnail_mask.py")
    inputs = spec / "fixtures/hist-01-authorized-thumbnail-mask/0.1.0/inputs.json"
    digest = run(sys.executable, checker, "--input-digest", capture_output=True).stdout.strip()
    # Only packed synthetic byte streams cross this test boundary. The Lua runner
    # neither supplies digests nor gets to choose which pixels the evidence reports.
    width, height = 256, 144
    adjacent = {y * width + x for x, y in ((9, 10), (13, 12), (10, 9), (12, 13),
                                               (253, 142), (254, 141), (253, 143))}
    with TemporaryDirectory(prefix="gsa-thumbnail-replay-") as name:
        directory = Path(name)
        run(lua, str(ROOT / "tests/story_thumbnail_mask_conformance.lua"), str(resource),
            str(inputs), str(directory))
        passes = []
        for attempt in (1, 2):
            source = (directory / f"source-{attempt}.rgb").read_bytes()
            derived = (directory / f"derived-{attempt}.rgb").read_bytes()
            if not len(source) == len(derived) == 3 * width * height:
                raise SystemExit("Synthetic thumbnail must contain exactly 256 x 144 RGB8 pixels")
            changed = [i // 3 for i in range(0, len(source), 3) if source[i:i+3] != derived[i:i+3]]
            if adjacent.intersection(changed):
                raise SystemExit("Mask altered an adjacent pixel outside the authorized regions")
            passes.append({"source_sha256": sha256(source).hexdigest(),
                           "derived_sha256": sha256(derived).hexdigest(),
                           "changed_pixel_indices": changed})
        runtime = (directory / "runtime.txt").read_text(encoding="utf-8").strip()

    output.write_text(json.dumps({"implementation": "gsa-mta", "revision": revision,
                                 "runtime": runtime, "input_sha256": digest, "runs": passes}) + "\n",
                      encoding="utf-8")
    run(sys.executable, checker, "--results", str(output))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--spec", type=Path, required=True)
    parser.add_argument("--lua", default="lua5.1")
    parser.add_argument("--landmark-catalog", type=Path,
                        help="Pinned shared survey-landmark catalog used by the story command check")
    parser.add_argument("--output", type=Path, default=Path("results.json"))
    parser.add_argument("--camera-output", type=Path, default=Path("camera-results.json"))
    parser.add_argument("--facade-output", type=Path, default=Path("facade-results.json"))
    parser.add_argument("--progression-output", type=Path, default=Path("progression-results.json"))
    parser.add_argument("--tunnel-vertical-output", type=Path, default=Path("tunnel-vertical-results.json"))
    parser.add_argument("--tunnel-coverage-output", type=Path, default=Path("tunnel-coverage-results.json"))
    parser.add_argument("--tunnel-custody-output", type=Path, default=Path("tunnel-custody-results.json"))
    parser.add_argument("--viaduct-height-output", type=Path, default=Path("viaduct-height-results.json"))
    parser.add_argument("--rain-filter-output", type=Path, default=Path("rain-filter-results.json"))
    parser.add_argument("--story-image-output", type=Path, default=Path("story-image-results.json"))
    parser.add_argument("--story-image-fraction-output", type=Path, default=Path("story-image-fraction-results.json"))
    parser.add_argument("--thumbnail-mask-output", type=Path, default=Path("thumbnail-mask-results.json"))
    parser.add_argument("--photographic-review-output", type=Path, default=Path("photographic-review-results.json"))
    args = parser.parse_args()
    outputs = (args.output, args.camera_output, args.facade_output, args.progression_output,
               args.tunnel_vertical_output, args.tunnel_coverage_output, args.tunnel_custody_output,
               args.viaduct_height_output, args.rain_filter_output, args.story_image_output,
               args.story_image_fraction_output, args.thumbnail_mask_output, args.photographic_review_output)
    if len({path.resolve() for path in outputs}) != len(outputs):
        parser.error("Conformance evidence requires distinct output paths")
    spec = args.spec.resolve()
    pinned = (ROOT / "SPEC_REVISION").read_text().strip()
    sha = run("git", "-C", str(spec), "rev-parse", "HEAD", capture_output=True).stdout.strip()
    if sha != pinned or run("git", "-C", str(spec), "status", "--porcelain", "--untracked-files=no", capture_output=True).stdout.strip():
        raise SystemExit("Shared spec checkout must be clean and pinned to " + pinned)
    checker = str(spec / "tools/check.py")
    run(sys.executable, checker)
    digest = run(sys.executable, checker, "--input-digest", capture_output=True).stdout.strip()
    rev = run("git", "-C", str(ROOT), "rev-parse", "HEAD", capture_output=True).stdout.strip()
    resource = ROOT / "resources/gsa"
    for script in ET.parse(resource / "meta.xml").getroot().findall("script"):
        path = resource / script.attrib["src"]
        # Parse without invoking engine functions.
        run(args.lua, "-e", "assert(loadfile(" + repr(str(path)) + "))")
    run(args.lua, str(ROOT / "tests/runner.lua"), str(resource), str(spec),
        str(args.output.resolve()), rev, digest)
    run(sys.executable, checker, "--results", str(args.output.resolve()))
    camera_input = spec / "fixtures/mms-camera/0.2.0/inputs.json"
    camera_output = str(args.camera_output.resolve())
    run(args.lua, str(ROOT / "tests/camera_conformance.lua"), str(resource),
        str(camera_input), camera_output, rev, sha256(camera_input.read_bytes()).hexdigest())
    run(sys.executable, str(spec / "tools/check_camera.py"), "--results", camera_output)
    facade_checker = str(spec / "tools/check_facade.py")
    facade_suite = spec / "fixtures/mms-facade/0.3.0"
    facade_output = str(args.facade_output.resolve())
    run(sys.executable, facade_checker)
    facade_digest = run(sys.executable, facade_checker, "--input-digest", capture_output=True).stdout.strip()
    run(args.lua, str(ROOT / "tests/facade_conformance.lua"), str(resource),
        str(facade_suite / "inputs.json"), str(facade_suite / "evaluation.json"),
        facade_output, rev, facade_digest)
    run(sys.executable, facade_checker, "--results", facade_output)
    story_image_checker = str(spec / "tools/check_story_facade_coverage.py")
    story_image_input = spec / "fixtures/hist-01-image-coverage/0.1.0/inputs.json"
    story_image_output = str(args.story_image_output.resolve())
    story_image_digest = run(sys.executable, story_image_checker, "--input-digest", capture_output=True).stdout.strip()
    run(args.lua, str(ROOT / "tests/story_photo_coverage_conformance.lua"), str(resource),
        str(story_image_input), story_image_output, rev, story_image_digest)
    run(sys.executable, story_image_checker, "--results", story_image_output)
    fraction_checker = str(spec / "tools/check_story_image_fraction.py")
    fraction_input = spec / "fixtures/hist-01-reviewed-images/0.1.0/inputs.json"
    fraction_output = str(args.story_image_fraction_output.resolve())
    fraction_digest = run(sys.executable, fraction_checker, "--input-digest", capture_output=True).stdout.strip()
    run(args.lua, str(ROOT / "tests/story_image_fraction_conformance.lua"), str(resource),
        str(fraction_input), fraction_output, rev, fraction_digest)
    run(sys.executable, fraction_checker, "--results", fraction_output)
    photographic_checker = str(spec / "tools/check_story_photographic_review.py")
    photographic_input = spec / "fixtures/hist-01-photographic-review/0.1.0/inputs.json"
    photographic_output = str(args.photographic_review_output.resolve())
    run(args.lua, str(ROOT / "tests/story_photographic_review.lua"), str(resource),
        str(photographic_input), photographic_output, rev, sha256(photographic_input.read_bytes()).hexdigest())
    run(sys.executable, photographic_checker, "--results", photographic_output)
    thumbnail_mask_evidence(args.lua, resource, spec, rev, args.thumbnail_mask_output.resolve())
    progression_checker = str(spec / "tools/check_progression.py")
    progression_input = spec / "fixtures/hist-01-progression/0.1.0/inputs.json"
    progression_output = str(args.progression_output.resolve())
    progression_digest = sha256(progression_input.read_bytes()).hexdigest()
    run(args.lua, str(ROOT / "tests/progression_conformance.lua"), str(resource),
        str(progression_input), progression_output, rev, progression_digest)
    run(sys.executable, progression_checker, "--results", progression_output)
    tunnel_checker = str(spec / "tools/check_tunnel.py")
    tunnel_input = spec / "fixtures/hist-06-vertical-qc/0.1.0/inputs.json"
    tunnel_output = str(args.tunnel_vertical_output.resolve())
    tunnel_digest = run(sys.executable, tunnel_checker, "--input-digest", capture_output=True).stdout.strip()
    run(args.lua, str(ROOT / "tests/tunnel_vertical_conformance.lua"), str(resource),
        str(tunnel_input), tunnel_output, rev, tunnel_digest)
    run(sys.executable, tunnel_checker, "--results", tunnel_output)
    run(args.lua, str(ROOT / "tests/tunnel_plate_practice_boundary.lua"), str(resource), str(tunnel_input))
    run(args.lua, str(ROOT / "tests/tunnel_review_practice_boundary.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_stop_practice_boundary.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_portal_walk_boundary.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_park_boundary.lua"), str(resource))
    coverage_checker = str(spec / "tools/check_tunnel_coverage.py")
    coverage_input = spec / "fixtures/hist-06-coverage-qc/0.1.0/inputs.json"
    coverage_output = str(args.tunnel_coverage_output.resolve())
    coverage_digest = run(sys.executable, coverage_checker, "--input-digest", capture_output=True).stdout.strip()
    run(args.lua, str(ROOT / "tests/tunnel_coverage_conformance.lua"), str(resource),
        str(coverage_input), coverage_output, rev, coverage_digest)
    run(sys.executable, coverage_checker, "--results", coverage_output)
    custody_checker = str(spec / "tools/check_tunnel_custody.py")
    custody_input = spec / "fixtures/hist-06-custody/0.1.0/inputs.json"
    custody_output = str(args.tunnel_custody_output.resolve())
    custody_digest = run(sys.executable, custody_checker, "--input-digest", capture_output=True).stdout.strip()
    run(args.lua, str(ROOT / "tests/tunnel_custody_conformance.lua"), str(resource),
        str(custody_input), custody_output, rev, custody_digest)
    run(sys.executable, custody_checker, "--results", custody_output)
    run(args.lua, str(ROOT / "tests/tunnel_office_binding.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_pose.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_capture.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_nav_stop.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_pulse_capture.lua"), str(resource))
    run(sys.executable, str(ROOT / "tests/tunnel_course_export.py"), args.lua)
    run(sys.executable, str(ROOT / "tests/harbor_tunnel_models.py"))
    run(args.lua, str(ROOT / "tests/harbor_tunnel_asset_kit.lua"), str(ROOT / "resources/gsa_harbor_tunnel"))
    run(args.lua, str(ROOT / "tests/harbor_preview.lua"), str(ROOT / "resources/gsa_harbor_preview"))
    run(args.lua, str(ROOT / "tests/tunnel_surfaces.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_returns.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_pending_buffer.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_verified_offload.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_chunked_offload.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_async_transfer.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/bus_inventory.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/bus_lane.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/bus_lane_practice.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/bus_reference_sweep.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/bus_observed_nav.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/bus_truth_resampler.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/bus_mems_observation.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/bus_modeled_nav_replay.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/panoramic_mounts.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/panoramic_exposure.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/panoramic_visibility.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/panoramic_motion.lua"), str(resource))
    run(sys.executable, str(ROOT / "tests/tunnel_chunk_store_sql.py"))
    run(sys.executable, str(ROOT / "tests/viaduct_chunk_store_sql.py"))
    run(sys.executable, str(ROOT / "tests/finale_chunk_staging_sql.py"))
    run(sys.executable, str(ROOT / "tests/native_manifest_boundary.py"))
    run(args.lua, str(ROOT / "tests/tunnel_full_route.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_tick_window.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_ground_bracket.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_slice.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_fixed_transform.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/tunnel_recorded_office.lua"), str(resource))
    viaduct_checker = str(spec / "tools/check_viaduct_heights.py")
    viaduct_input = spec / "fixtures/hist-07-height-form/0.1.0/inputs.json"
    viaduct_output = str(args.viaduct_height_output.resolve())
    viaduct_digest = run(sys.executable, viaduct_checker, "--input-digest", capture_output=True).stdout.strip()
    run(args.lua, str(ROOT / "tests/viaduct_height_conformance.lua"), str(resource),
        str(viaduct_input), viaduct_output, rev, viaduct_digest)
    run(sys.executable, viaduct_checker, "--results", viaduct_output)
    run(args.lua, str(ROOT / "tests/height_practice_boundary.lua"), str(resource), str(viaduct_input))
    control_lesson = spec / "fixtures/hist-01-control-lesson/0.1.0/example.json"
    run(sys.executable, "-m", "unittest", "discover", "-s", str(spec / "tests"), "-p", "test_hist_01_control_lesson.py")
    run(args.lua, str(ROOT / "tests/control_practice_boundary.lua"), str(resource), str(control_lesson))
    run(args.lua, str(ROOT / "tests/survey_window_boundary.lua"), str(resource))
    rain_checker = str(spec / "tools/check_rain_filter.py")
    rain_input = spec / "fixtures/hist-08-rain-filter/0.1.0/inputs.json"
    rain_output = str(args.rain_filter_output.resolve())
    rain_digest = run(sys.executable, rain_checker, "--input-digest", capture_output=True).stdout.strip()
    run(args.lua, str(ROOT / "tests/rain_filter_conformance.lua"), str(resource),
        str(rain_input), rain_output, rev, rain_digest)
    run(sys.executable, rain_checker, "--results", rain_output)
    run(args.lua, str(ROOT / "tests/rain_practice_boundary.lua"), str(resource), str(rain_input))
    serra_suite = spec / "fixtures/hist-09-boundary-pair/0.1.0"
    run(args.lua, str(ROOT / "tests/serra_boundary_pair.lua"), str(resource),
        str(serra_suite / "inputs.json"), str(serra_suite / "expected.json"))
    run(args.lua, str(ROOT / "tests/serra_practice_boundary.lua"), str(resource))
    works_suite = spec / "fixtures/hist-10-works-delivery/0.1.0"
    works_geometry = spec / "fixtures/hist-10-works-geometry/0.1.0"
    run(args.lua, str(ROOT / "tests/port_works_geometry.lua"), str(resource),
        str(works_geometry / "inputs.json"), str(works_geometry / "expected.json"))
    works_range = spec / "fixtures/hist-10-works-range/0.1.0"
    run(args.lua, str(ROOT / "tests/port_works_range.lua"), str(resource),
        str(works_range / "inputs.json"), str(works_range / "expected.json"))
    run(args.lua, str(ROOT / "tests/port_works_slice.lua"), str(resource),
        str(works_range / "inputs.json"), str(works_range / "expected.json"))
    run(args.lua, str(ROOT / "tests/port_works_surfaces.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/port_works_capture.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/port_works_returns.lua"), str(resource))
    works_transfer = spec / "fixtures/hist-10-field-transfer/0.1.0"
    run(args.lua, str(ROOT / "tests/port_works_transfer.lua"), str(resource),
        str(works_transfer / "inputs.json"), str(works_transfer / "expected.json"))
    run(args.lua, str(ROOT / "tests/port_works_review.lua"), str(resource),
        str(works_suite / "inputs.json"), str(works_suite / "expected.json"))
    works_office_window = spec / "fixtures/hist-10-works-office-window/0.1.0"
    run(args.lua, str(ROOT / "tests/port_works_office_window.lua"), str(resource),
        str(works_office_window / "inputs.json"), str(works_office_window / "expected.json"))
    works_office_density = spec / "fixtures/hist-10-works-office-density/0.1.0"
    run(args.lua, str(ROOT / "tests/port_works_office_density.lua"), str(resource),
        str(works_office_density / "inputs.json"), str(works_office_density / "expected.json"))
    viaduct_underside_grid = spec / "fixtures/hist-07-underside-grid/0.1.0"
    run(args.lua, str(ROOT / "tests/viaduct_underside_grid.lua"), str(resource),
        str(viaduct_underside_grid / "inputs.json"), str(viaduct_underside_grid / "expected.json"))
    viaduct_underside_panels = spec / "fixtures/hist-07-underside-panels/0.1.0"
    run(args.lua, str(ROOT / "tests/viaduct_underside_panels.lua"), str(resource),
        str(viaduct_underside_panels / "inputs.json"), str(viaduct_underside_panels / "expected.json"))
    run(args.lua, str(ROOT / "tests/viaduct_prepared_office.lua"), str(resource), str(viaduct_input))
    run(args.lua, str(ROOT / "tests/viaduct_density_stream.lua"), str(resource), str(viaduct_input))
    viaduct_buffer = spec / "fixtures/hist-07-viaduct-buffer/0.1.0"
    run(args.lua, str(ROOT / "tests/viaduct_pending.lua"), str(resource),
        str(viaduct_buffer / "inputs.json"), str(viaduct_buffer / "expected.json"))
    run(args.lua, str(ROOT / "tests/viaduct_chunks.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/viaduct_chunk_decoder.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/viaduct_read_batch.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/viaduct_protected_view.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/viaduct_projection_windows.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/viaduct_ordered_points.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/viaduct_store_callbacks.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/viaduct_async_transfer.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/viaduct_protection.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/viaduct_office_scheduler.lua"), str(resource))
    viaduct_pads = spec / "fixtures/hist-07-viaduct-pads/0.1.0"
    run(args.lua, str(ROOT / "tests/viaduct_field_pads.lua"), str(resource),
        str(viaduct_pads / "inputs.json"), str(viaduct_pads / "expected.json"))
    viaduct_field_range = spec / "fixtures/hist-07-viaduct-range/0.1.0"
    run(args.lua, str(ROOT / "tests/viaduct_field_range.lua"), str(resource),
        str(viaduct_field_range / "inputs.json"), str(viaduct_field_range / "expected.json"))
    run(args.lua, str(ROOT / "tests/viaduct_lidar_slice.lua"), str(resource),
        str(viaduct_field_range / "expected.json"))
    run(args.lua, str(ROOT / "tests/viaduct_recorded_office.lua"), str(resource),
        str(viaduct_field_range / "expected.json"), str(viaduct_input))
    viaduct_recollection = spec / "fixtures/hist-07-viaduct-recollection/0.1.0"
    run(args.lua, str(ROOT / "tests/viaduct_recollection.lua"), str(resource), str(viaduct_input),
        str(viaduct_recollection / "inputs.json"), str(viaduct_recollection / "expected.json"))
    run(args.lua, str(ROOT / "tests/viaduct_grid_practice_boundary.lua"), str(resource), str(viaduct_input))
    run(args.lua, str(ROOT / "tests/viaduct_capture.lua"), str(resource))
    viaduct_surfaces = spec / "fixtures/hist-07-viaduct-surface/0.1.0"
    run(args.lua, str(ROOT / "tests/viaduct_surfaces.lua"), str(resource),
        str(viaduct_surfaces / "inputs.json"), str(viaduct_surfaces / "expected.json"))
    works_office_panels = spec / "fixtures/hist-10-works-office-panels/0.1.0"
    run(args.lua, str(ROOT / "tests/port_works_office_panels.lua"), str(resource),
        str(works_office_panels / "inputs.json"), str(works_office_panels / "expected.json"))
    run(args.lua, str(ROOT / "tests/port_works_practice_boundary.lua"), str(resource))
    finale_geometry = spec / "fixtures/hist-11-sector-geometry/0.1.0"
    run(args.lua, str(ROOT / "tests/finale_sector_geometry.lua"), str(resource),
        str(finale_geometry / "inputs.json"), str(finale_geometry / "expected.json"))
    finale_range = spec / "fixtures/hist-11-sector-range/0.1.0"
    run(args.lua, str(ROOT / "tests/finale_sector_range.lua"), str(resource),
        str(finale_range / "inputs.json"), str(finale_range / "expected.json"))
    run(args.lua, str(ROOT / "tests/finale_sector_recorded_slice.lua"), str(resource),
        str(finale_range / "expected.json"))
    finale_field = spec / "fixtures/hist-11-sector-field/0.1.0"
    run(args.lua, str(ROOT / "tests/finale_sector_field.lua"), str(resource),
        str(finale_field / "inputs.json"), str(finale_field / "expected.json"))
    run(args.lua, str(ROOT / "tests/finale_sector_camera.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/finale_sector_capture.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/finale_sector_pending.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/finale_sector_pending_lease.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/finale_sector_chunks.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/finale_sector_transfer.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/finale_campaign_receipt.lua"), str(resource))
    finale_office = spec / "fixtures/hist-11-sector-office-preparation/0.1.0"
    run(args.lua, str(ROOT / "tests/finale_sector_office_preparation.lua"), str(resource),
        str(finale_office / "inputs.json"), str(finale_office / "expected.json"))
    finale_support = spec / "fixtures/hist-11-sector-strip-support/0.1.0"
    run(args.lua, str(ROOT / "tests/finale_sector_strip_support.lua"), str(resource),
        str(finale_support / "inputs.json"), str(finale_support / "expected.json"))
    finale_fit = spec / "fixtures/hist-11-sector-pavement-fit/0.1.0"
    run(args.lua, str(ROOT / "tests/finale_sector_pavement_fit.lua"), str(resource),
        str(finale_fit / "inputs.json"), str(finale_fit / "expected.json"))
    finale_pavement_qc = spec / "fixtures/hist-11-sector-pavement-qc/0.1.0"
    run(args.lua, str(ROOT / "tests/finale_sector_pavement_qc.lua"), str(resource),
        str(finale_pavement_qc / "inputs.json"), str(finale_pavement_qc / "expected.json"))
    finale_replay = spec / "fixtures/hist-11-sector-pavement-replay/0.1.0"
    run(args.lua, str(ROOT / "tests/finale_sector_pavement_replay.lua"), str(resource),
        str(finale_replay / "inputs.json"), str(finale_replay / "expected.json"))
    finale_unique = spec / "fixtures/hist-11-sector-cloud-unique/0.1.0"
    run(args.lua, str(ROOT / "tests/finale_sector_cloud_unique.lua"), str(resource),
        str(finale_unique / "inputs.json"), str(finale_unique / "expected.json"))
    finale_grid = spec / "fixtures/hist-11-sector-cloud-grid/0.1.0"
    run(args.lua, str(ROOT / "tests/finale_sector_cloud_grid.lua"), str(resource),
        str(finale_grid / "inputs.json"), str(finale_grid / "expected.json"))
    cloud_replay = spec / "fixtures/hist-11-sector-cloud-replay/0.1.0"
    run(args.lua, str(ROOT / "tests/finale_sector_cloud_replay.lua"), str(resource),
        str(cloud_replay / "inputs.json"), str(cloud_replay / "expected.json"))
    finale_planes = spec / "fixtures/hist-11-sector-cloud-planes/0.1.0"
    run(args.lua, str(ROOT / "tests/finale_sector_cloud_planes.lua"), str(resource),
        str(finale_planes / "inputs.json"), str(finale_planes / "expected.json"),
        str(finale_geometry / "expected.json"))
    run(args.lua, str(ROOT / "tests/finale_sector_protected_review.lua"), str(resource))
    finale_suite = spec / "fixtures/hist-11-sector-delivery/0.1.0"
    run(args.lua, str(ROOT / "tests/finale_sector_review.lua"), str(resource),
        str(finale_suite / "inputs.json"), str(finale_suite / "expected.json"))
    finale_rollup = spec / "fixtures/hist-11-sector-report-rollup/0.1.0"
    run(args.lua, str(ROOT / "tests/finale_sector_report_rollup.lua"), str(resource),
        str(finale_rollup / "inputs.json"), str(finale_rollup / "expected.json"))
    run(args.lua, str(ROOT / "tests/finale_practice_boundary.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/camera.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/calibration.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/facades.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/hud_boundary.lua"), str(resource))
    landmark_args = [str(args.landmark_catalog.resolve())] if args.landmark_catalog else []
    run(args.lua, str(ROOT / "tests/hist01_story_custody.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/hist01_vehicle_loss_plan.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/deployed_vehicle_identity.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/confirmed_vehicle_loss.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/story_boundary.lua"), str(resource), *landmark_args)
    run(args.lua, str(ROOT / "tests/story_guide_hud_client.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/drainage.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/sidewalk.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/optional_sidewalk.lua"), str(resource),
        str(spec / "fixtures/proc-calcadas-offers/0.1.0/offers.json"))
    run(args.lua, str(ROOT / "tests/optional_sidewalk_boundary.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/optional_drainage.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/optional_drainage_practice.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/optional_contract_clock.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/optional_drainage_receipt.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/optional_drainage_career.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/optional_drainage_paid.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/university_offload_boundary.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/signs.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/lidar.lua"), str(resource),
        str(ROOT / "tests/fixtures/original-l4-facade-fan.json"))
    run(args.lua, str(ROOT / "tests/fleet.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/navigation.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/platform.lua"), str(resource))
    run(args.lua, str(ROOT / "tests/quality.lua"), str(resource))


if __name__ == "__main__":
    main()
