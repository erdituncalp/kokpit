"""Run the generated XCTest bundle in a temporary home and workspace."""
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile

derived = Path(sys.argv[1])
products = derived / "Build/Products"
plans = list(products.glob("Kokpit_*.xctestrun"))
if len(plans) != 1:
    sys.exit(f"Expected one Kokpit test plan in {products}, found {len(plans)}")
plan = plistlib.loads(plans[0].read_bytes())
if "TestConfigurations" in plan:
    targets = [target for config in plan["TestConfigurations"] for target in config["TestTargets"]]
else:
    targets = [plan["KokpitTests"]]
if not targets:
    sys.exit("No test targets found.")
# Keep __TESTROOT__ relative to the original Products directory.
with tempfile.TemporaryDirectory(prefix="kokpit-tests-") as home, \
     tempfile.NamedTemporaryFile(dir=products, suffix=".xctestrun") as copy:
    for target in targets:
        target.setdefault("EnvironmentVariables", {}).update({
            "HOME": home, "CFFIXED_USER_HOME": home,
            "KOKPIT_WORKSPACE": str(Path(home) / "Kokpit/workspace.json"),
            "GIT_CONFIG_GLOBAL": "/dev/null",
        })
    plistlib.dump(plan, copy)
    copy.flush()
    subprocess.run(["xcodebuild", "test-without-building", "-xctestrun", copy.name,
                    "-destination", "platform=macOS", "-derivedDataPath", str(derived)], check=True)
