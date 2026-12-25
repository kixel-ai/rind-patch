//! Refuses `dev-tests-only` outside development builds, as aws-lc-rs's build script does.

use std::env;

fn main() {
    println!("cargo:rerun-if-env-changed=AWS_LC_RS_DEV_TESTS_ONLY");

    // As in aws-lc-rs, the variable overrides the feature in either direction, but
    // only for this guard: the adapter's API follows the feature alone.
    let dev_tests_only = match env::var_os("AWS_LC_RS_DEV_TESTS_ONLY") {
        Some(value) => value == "1",
        None => cfg!(feature = "dev-tests-only"),
    };
    if !dev_tests_only {
        return;
    }

    let profile = env::var("PROFILE").expect("Cargo sets PROFILE for build scripts");
    assert!(
        ["dev", "debug", "test"]
            .iter()
            .any(|name| profile.contains(name)),
        "dev-tests-only feature only allowed for dev profile builds"
    );
}
