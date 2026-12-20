use super::*;
use serde_json::{Value, json};

fn image(width: u32, height: u32, mut pixel: impl FnMut(u32, u32) -> Pixel) -> Frame {
    let mut pixels = vec![];
    for y in 0..height {
        for x in 0..width {
            pixels.push(pixel(x, y))
        }
    }
    Frame {
        color: "Linear RGB",
        area: [0, 0, width, height],
        sensor: false,
        alpha: None,
        width,
        height,
        pixels,
    }
}
fn process(src: &Frame, recipe: Value) -> Vec<Pixel> {
    let recipe = serde_json::from_value(recipe).unwrap();
    let render = Render::new(prepare(src, &recipe), &recipe);
    render
        .src
        .pixels
        .iter()
        .enumerate()
        .map(|(i, &p)| render.pixel(i, p))
        .collect()
}
fn constant() -> Frame {
    image(11, 11, |_, _| [0.18; 3])
}
fn near(a: f32, b: f32) {
    assert!((a - b).abs() < 0.00001, "{a} != {b}")
}

#[test]
fn print_filters_use_source_color_and_preserve_neutrals() {
    let patches = image(6, 1, |x, _| {
        [
            [0.8, 0.3, 0.16],
            [0., 0., 1.],
            [1., 0., 0.],
            [0.18; 3],
            [0.; 3],
            [1.; 3],
        ][x as usize]
    });
    let print = |mix: [u8; 3], amount: i32| {
        process(
            &patches,
            json!({"look":{"version":1,"settings":{"mono":mix},"amount":amount}}),
        )
    };
    let sky = print([85, 14, 1], 100);
    let skin = print([52, 42, 6], 100);
    let contact = print([21, 72, 7], 100);
    assert!(sky[1][0] < contact[1][0] && sky[2][0] > contact[2][0]);
    assert!(skin[0][0] > contact[0][0]);
    for p in sky.iter().chain(&skin).chain(&contact) {
        assert_eq!(p, &[p[0]; 3]);
    }
    for (printed, original) in sky.iter().zip(&patches.pixels).skip(3) {
        near(printed[0], original[0]);
    }
    assert_eq!(print([85, 14, 1], -1), patches.pixels);
    assert_eq!(print([85, 14, 1], 150), sky);
    let half = print([85, 14, 1], 50);
    for i in 0..6 {
        for j in 0..3 {
            near(half[i][j], (sky[i][j] + patches.pixels[i][j]) / 2.);
        }
    }
    let broken: Recipe = serde_json::from_value(
        json!({"look":{"version":1,"amount":50,"settings":{"mono":[100,-1,1]}}}),
    )
    .unwrap();
    assert!(broken.validate().is_err());
}

#[test]
fn identity_and_exposure_are_linear_without_mutation() {
    let src = constant();
    let original = src.pixels.clone();
    assert!(matches!(
        prepare(&src, &Recipe::default()),
        Cow::Borrowed(_)
    ));
    assert_eq!(
        process(&src, json!({"curve":[[0,0],[0.5,0.5],[1,1]]})),
        original
    );
    for (ev, k) in [(1., 2.), (-1., 0.5), (20., 32.), (-20., 1. / 32.)] {
        assert_eq!(process(&src, json!({"exposure":ev}))[0], [0.18 * k; 3]);
    }
    assert_eq!(src.pixels, original);
}

#[test]
fn every_global_control_is_effective_and_clamped() {
    let src = image(41, 31, |x, y| {
        let v = ((x * 7 + y * 3) % 40) as f32 / 40.;
        [v, v * 0.72, v * 0.41]
    });
    for key in [
        "contrast",
        "highlights",
        "shadows",
        "whites",
        "blacks",
        "temperature",
        "tint",
        "vibrance",
        "saturation",
        "clarity",
        "sharpen",
        "grain",
        "denoise",
        "vignette",
    ] {
        let pixels = process(&src, json!({(key):100}));
        assert!(pixels != src.pixels, "{key} had no effect");
        assert_eq!(pixels, process(&src, json!({(key):130})), "{key}");
        assert!(pixels.iter().flatten().all(|v| v.is_finite()));
    }
    let p = process(&src, json!({"saturation":-100}));
    for [r, g, b] in p {
        near(r, g);
        near(g, b);
    }
    let p = process(&constant(), json!({"vignette":80}));
    assert!(p[0][0] < p[60][0]);
    near(p[60][0], 0.18);
    let p = process(&constant(), json!({"curve":[[0,0],[0.45,0.76],[1,1]]}));
    assert!(p[0][0] > 0.5);
}

#[test]
fn channel_curves_chroma_and_highlight_hue_are_independent() {
    let src = constant();
    let lifted = process(&src, json!({"red":[[0,0],[0.46,0.7],[1,1]]}))[0];
    assert!(lifted[0] > 0.4);
    near(lifted[1], 0.18);
    near(lifted[2], 0.18);
    let noisy = image(3, 3, |x, y| {
        if (x, y) == (1, 1) {
            [0.4, 0.2, 0.3]
        } else {
            [0.25; 3]
        }
    });
    let smooth = process(&noisy, json!({"chroma":100}))[4];
    near(luma(smooth), luma(noisy.pixels[4]));
    assert!(smooth[0] - smooth[1] < 0.07);
    let mut raw = image(1, 1, |_, _| [1.1, 0.55, 0.11]);
    raw.sensor = true;
    let shot = process(&raw, json!({"rolloff":100}))[0];
    near(shot[0] / shot[1], 2.);
    near(shot[0] / shot[2], 10.);
    assert!(shot[0] < 1.);
}
#[test]
fn hue_ranges_are_local_and_wrap_across_red() {
    let src = image(3, 1, |x, _| match x {
        0 => [0.5, 0.03, 0.03],
        1 => [0.03, 0.5, 0.03],
        _ => [0.1; 3],
    });
    for key in ["hue", "sat", "lum"] {
        let p = process(&src, json!({(key):[80,0,0,0,0,0,0,0]}));
        assert_ne!(p[0], src.pixels[0]);
        assert_eq!(p[1..], src.pixels[1..]);
    }
    let p = process(&src, json!({"hue":[-100,0,0,0,0,0,0,0]}));
    assert!(p[0][2] > p[0][1]);
}

#[test]
fn radial_brush_linear_and_inversion() {
    let src = constant();
    let masked = |m: Value| process(&src, json!({"masks":[m]}));
    let mut circle =
        json!({"type":"radial","x":0.5,"y":0.5,"radius":0.37,"feather":0.75,"exposure":1});
    let p = masked(circle.clone());
    near(p[60][0], 0.36);
    near(p[0][0], 0.18);
    assert!(p[62][0] > 0.18 && p[62][0] < 0.36);
    circle["invert"] = json!(true);
    let inv = masked(circle);
    for i in 0..121 {
        near(p[i][0] + inv[i][0], 0.54)
    }
    let p = masked(
        json!({"type":"brush","radius":0.08,"points":[[0.1,0.5],[0.9,0.5],[0.1,0.5]],"exposure":1}),
    );
    for x in 1..10 {
        near(p[55 + x][0], 0.36);
        near(p[44 + x][0], 0.18);
    }
    let two = masked(
        json!({"type":"brush","radius":0.09,"points":[[0.1,0.5],[0.9,0.5]],"breaks":[1],"exposure":1}),
    );
    near(two[56][0], 0.36);
    near(two[60][0], 0.18);
    near(two[64][0], 0.36);
    let blank = masked(json!({"type":"brush","radius":0.5,"exposure":1}));
    assert_eq!(blank, src.pixels);
    let p = masked(json!({"type":"linear","x":0.2,"x2":0.8,"y":0.5,"y2":0.5,"exposure":1}));
    near(p[55][0], 0.18);
    near(p[60][0], 0.27);
    near(p[65][0], 0.36);
    let p = masked(json!({"type":"brush","points":[[0.5,0.5]],"radius":0.1,"temperature":100}));
    assert!(p[60][0] > p[60][2]);
    near(p[0][0], 0.18);
}

#[test]
fn detail_filters_have_no_seams_or_edge_darkening() {
    for (width, height) in [(1, 1), (1, 511), (457, 1), (117, 161)] {
        let src = image(width, height, |_, _| [0.42; 3]);
        let p = process(&src, json!({"denoise":80,"sharpen":100,"clarity":100}));
        for v in p {
            near(v[0], 0.42);
        }
    }
    let src = image(11, 11, |x, y| {
        if (x, y) == (5, 5) {
            [0.21; 3]
        } else {
            [0.18; 3]
        }
    });
    assert!(process(&src, json!({"denoise":100}))[60][0] < 0.21);
    assert!(process(&src, json!({"sharpen":100}))[60][0] > 0.21);
}
