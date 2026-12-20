use serde_json::{Value, json};
use std::{
    io::{BufRead, BufReader, Read, Write},
    path::Path,
    process::{Child, ChildStdout, Command, Stdio},
    time::Instant,
};

struct Worker {
    child: Child,
    out: BufReader<ChildStdout>,
}
impl Worker {
    fn new() -> Self {
        let mut child = Command::new(env!("CARGO_BIN_EXE_plus2stop_engine"))
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()
            .unwrap();
        let out = BufReader::new(child.stdout.take().unwrap());
        Self { child, out }
    }
    fn send(&mut self, line: &[u8]) -> (Value, Vec<u8>) {
        let input = self.child.stdin.as_mut().unwrap();
        input.write_all(line).unwrap();
        input.write_all(b"\n").unwrap();
        input.flush().unwrap();
        let mut response = String::new();
        self.out.read_line(&mut response).unwrap();
        let header: Value = serde_json::from_str(&response).unwrap();
        let mut body = vec![0; header["bytes"].as_u64().unwrap_or(0) as usize];
        self.out.read_exact(&mut body).unwrap();
        (header, body)
    }
    fn request(&mut self, req: Value) -> (Value, Vec<u8>) {
        let (header, body) = self.send(req.to_string().as_bytes());
        assert!(header["error"].is_null(), "{header}");
        if req["op"] == "render" {
            let n = header["width"].as_u64().unwrap() * header["height"].as_u64().unwrap();
            assert_eq!(body.len() as u64, 4 * n);
            for c in 0..3 {
                let hist = header["histogram"][c].as_array().unwrap();
                assert_eq!(hist.len(), 256);
                assert_eq!(hist.iter().map(|v| v.as_u64().unwrap()).sum::<u64>(), n);
            }
        }
        (header, body)
    }
}
impl Drop for Worker {
    fn drop(&mut self) {
        self.child.stdin.take();
        let _ = self.child.wait();
    }
}

#[test]
fn creative_layer_is_replaceable_across_tiles_thumbnails_and_export() {
    let tmp = tempfile::tempdir().unwrap();
    let path = tmp.path().join("colors.png");
    image::RgbImage::from_fn(180, 128, |x, y| {
        image::Rgb([(x * 3) as u8, (y * 2) as u8, (x + y) as u8])
    })
    .save(&path)
    .unwrap();
    let mut worker = Worker::new();
    let base = json!({"exposure":0.3,"temperature":11,"clarity":15,"masks":[{"type":"linear","exposure":0.35}],"crop":[0.05,0.1,0.9,1.0]});
    let render = |worker: &mut Worker, r: &Value| {
        worker.request(json!({"op":"render","path":path,"recipe":r}))
    };
    let old = render(&mut worker, &base).1;
    let mut recipe = base.clone();
    recipe["look"] = json!({"version":1,"amount":0,"settings":{"mono":[24,68,8],"clarity":20,"grain":12,"contrast":23}});
    assert_eq!(render(&mut worker, &recipe).1, old);
    recipe["look"]["amount"] = json!(100);
    let (meta, gray) = render(&mut worker, &recipe);
    assert_ne!(gray, old);
    assert!(gray.chunks_exact(4).all(|p| p[0] == p[1] && p[1] == p[2]));
    let (_, tile) =
        worker.request(json!({"op":"render","path":path,"region":[11,14,60,70],"recipe":recipe}));
    for (y, row) in tile.chunks_exact(60 * 4).enumerate() {
        let start = ((y + 14) * meta["width"].as_u64().unwrap() as usize + 11) * 4;
        for (a, b) in row.iter().zip(&gray[start..]) {
            assert!(a.abs_diff(*b) <= 1);
        }
    }
    let (_, thumb) = worker.request(json!({"op":"thumb","path":path,"size":100,"recipe":recipe}));
    let jpg = image::load_from_memory(&thumb).unwrap().to_rgb8();
    assert!(
        jpg.pixels()
            .all(|p| p[0].abs_diff(p[1]) <= 1 && p[1].abs_diff(p[2]) <= 1)
    );
    let output = tmp.path().join("print.png");
    worker.request(json!({"op":"export","path":path,"output":output,"recipe":recipe}));
    let export = image::open(output).unwrap().to_rgb8();
    for (p, q) in export.pixels().zip(gray.chunks_exact(4)) {
        assert!(p[0].abs_diff(q[0]) <= 1);
        assert_eq!(p[0], p[1]);
        assert_eq!(p[0], p[2]);
    }
    let mut b = recipe.clone();
    b["look"]["settings"] = json!({"temperature":30,"sat":[10,0,0,0,0,0,0,0]});
    let color = render(&mut worker, &b).1;
    assert_ne!(gray, color);
    let audition = |worker: &mut Worker, r: &Value| {
        worker
            .request(json!({"op":"render","path":path,"recipe":r,"size":960}))
            .1
    };
    assert_eq!(audition(&mut worker, &recipe), gray);
    assert_eq!(audition(&mut worker, &b), color);
    let mut flipped = b.clone();
    flipped["flip"] = json!(1);
    assert_eq!(
        audition(&mut worker, &flipped),
        render(&mut worker, &flipped).1
    );
    let digest = worker.request(json!({"op":"identify","path":path})).0;
    let proof = worker.request(
        json!({"op":"proof","expected":digest["sha256"],"path":path,"size":224,"recipe":recipe}),
    );
    assert_eq!(proof.1, gray);
    assert_eq!(render(&mut worker, &base).1, old);
    assert_eq!(render(&mut worker, &b).1, color);
    assert_eq!(render(&mut worker, &recipe).1, gray);
}

#[test]
fn sample_neutral_patch_under_projection_before_style() {
    let tmp = tempfile::tempdir().unwrap();
    let path = tmp.path().join("patch.png");
    image::RgbImage::from_fn(120, 120, |x, _| {
        if x < 60 {
            image::Rgb([110, 130, 148])
        } else {
            image::Rgb([255, 255, 255])
        }
    })
    .save(&path)
    .unwrap();
    let mut worker = Worker::new();
    let (wb,_)=worker.request(json!({"op":"neutral","path":path,"recipe":{"turns":1,"angle":4,"crop":[0.1,0.,1.,0.9],"temperature":100},"point":[0.5,0.25]}));
    assert_eq!(wb["count"], 121);
    let (normal, plain) = worker.request(json!({"op":"render","path":path}));
    let (overlay, marked) = worker.request(json!({"op":"render","path":path,"warnings":true}));
    assert_eq!(normal, overlay);
    assert_eq!(&plain[400..404], &[255; 4]);
    assert_eq!(&marked[400..404], &[255, 45, 55, 255]);
    assert_eq!(wb["limited"], false);
    let (_, pixels) = worker.request(json!({"op":"render","path":path,"recipe":wb}));
    for &v in &pixels[..3] {
        assert!(v.abs_diff(pixels[0]) <= 1);
    }
    let (bad, _) = worker.send(
        json!({"op":"neutral","path":path,"point":[0.8,0.5]})
            .to_string()
            .as_bytes(),
    );
    assert!(bad["error"].is_string());
}
#[test]
fn exif_precedes_flip_rotation_and_crop_for_every_codec() {
    use image::{
        ExtendedColorType, ImageEncoder,
        codecs::{jpeg::JpegEncoder, png::PngEncoder, webp::WebPEncoder},
    };
    use tiff::{
        encoder::{TiffEncoder, colortype::RGB8},
        tags::Tag,
    };
    let mut worker = Worker::new();
    let dir = tempfile::tempdir().unwrap();
    let img = image::RgbImage::from_fn(48, 24, |x, y| {
        image::Rgb([
            if x < 24 { 220 } else { 20 },
            if y < 12 { 220 } else { 20 },
            40,
        ])
    });
    // Little-endian TIFF directory containing a single orientation entry, 6 (90 CW).
    let exif = [
        73, 73, 42, 0, 8, 0, 0, 0, 1, 0, 18, 1, 3, 0, 1, 0, 0, 0, 6, 0, 0, 0, 0, 0, 0, 0,
    ];
    for ext in ["jpg", "png", "webp", "tiff"] {
        let path = dir.path().join(format!("oriented.{ext}"));
        let file = std::fs::File::create(&path).unwrap();
        if ext == "tiff" {
            let mut enc = TiffEncoder::new(file).unwrap();
            let mut image = enc.new_image::<RGB8>(48, 24).unwrap();
            image.encoder().write_tag(Tag::Orientation, 6u16).unwrap();
            image.write_data(img.as_raw()).unwrap();
        } else {
            fn write(mut enc: impl ImageEncoder, exif: &[u8], img: &image::RgbImage) {
                enc.set_exif_metadata(exif.to_vec()).unwrap();
                enc.write_image(img.as_raw(), 48, 24, ExtendedColorType::Rgb8)
                    .unwrap();
            }
            match ext {
                "jpg" => write(JpegEncoder::new_with_quality(file, 99), &exif, &img),
                "png" => write(PngEncoder::new(file), &exif, &img),
                _ => write(WebPEncoder::new_lossless(file), &exif, &img),
            }
        }
        let (h, bytes) = worker.request(json!({"op":"thumb","path":path,"size":30}));
        assert_eq!(h["width"], 24, "{ext}");
        assert_eq!(h["height"], 48, "{ext}");
        assert_eq!(
            image::load_from_memory(&bytes)
                .unwrap()
                .into_rgb8()
                .dimensions(),
            (15, 30)
        );
        let (h, p) = worker.request(json!({"op":"render","path":path}));
        assert_eq!(h["width"], 24);
        assert!(p[0] > 200 && p[1] < 40, "{ext}");
        let (h, p) = worker.request(
            json!({"op":"render","path":path,"recipe":{"flip":1,"turns":1,"crop":[0,0,0.5,0.5]}}),
        );
        assert_eq!(h["width"], 24);
        assert_eq!(h["height"], 12);
        assert!(p[0] < 40 && p[1] > 200, "{ext} {:?}", &p[..3]);
    }
}

#[test]
fn transparent_pixels_resize_without_color_bleed_and_roundtrip_straight() {
    let mut worker = Worker::new();
    let dir = tempfile::tempdir().unwrap();
    for ext in ["webp", "png", "tiff"] {
        let path = dir.path().join(format!("input.{ext}"));
        image::RgbaImage::from_raw(2, 1, vec![255, 0, 0, 255, 0, 0, 255, 0])
            .unwrap()
            .save(&path)
            .unwrap();
        let (_, p) = worker.request(json!({"op":"render","path":path,"size":1}));
        assert_eq!(p, [128, 0, 0, 128], "{ext}");
        for export in ["png", "tiff"] {
            let output = dir.path().join(format!("{ext}-out.{export}"));
            worker.request(json!({"op":"export","path":path,"size":1,"output":output}));
            assert_eq!(
                image::open(output).unwrap().to_rgba8().into_raw(),
                [255, 0, 0, 128]
            );
        }
    }
}

#[test]
fn tagged_rgb_is_color_managed_and_srgb_export_is_tagged() {
    use image::{ExtendedColorType, ImageDecoder, ImageEncoder, codecs::png::PngEncoder};
    let mut worker = Worker::new();
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("p3.png");
    let mut png = PngEncoder::new(std::fs::File::create(&path).unwrap());
    png.set_icc_profile(moxcms::ColorProfile::new_display_p3().encode().unwrap())
        .unwrap();
    png.write_image(
        &[200, 100, 100, 128, 128, 128],
        2,
        1,
        ExtendedColorType::Rgb8,
    )
    .unwrap();
    let (_, p) = worker.request(json!({"op":"render","path":path}));
    assert!(p[0] > 205 && p[1] < 100, "{p:?}");
    assert!(p[4..7].iter().all(|&x| x.abs_diff(128) <= 1), "{p:?}");
    for ext in ["png", "jpg", "tif"] {
        let output = dir.path().join(format!("managed.{ext}"));
        worker.request(json!({"op":"export","path":path,"output":output}));
        let icc = if ext == "tif" {
            tiff::decoder::Decoder::new(std::fs::File::open(&output).unwrap())
                .unwrap()
                .get_tag_u8_vec(tiff::tags::Tag::IccProfile)
                .unwrap()
        } else {
            image::ImageReader::open(&output)
                .unwrap()
                .into_decoder()
                .unwrap()
                .icc_profile()
                .unwrap()
                .unwrap()
        };
        assert!(moxcms::ColorProfile::new_from_slice(&icc).is_ok());
        if ext != "jpg" {
            let (_, q) = worker.request(json!({"op":"render","path":output}));
            assert!(
                p.iter().zip(&q).all(|(a, b)| a.abs_diff(*b) <= 1),
                "{p:?} vs {q:?}"
            );
        }
    }
}

#[test]
fn prepared_frame_cache_tracks_geometry_recipe_and_file() {
    let mut worker = Worker::new();
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("source.png");
    image::RgbImage::from_fn(60, 42, |x, y| {
        image::Rgb([(x * 3) as u8, 40, (y * 2) as u8])
    })
    .save(&path)
    .unwrap();
    let render = |worker: &mut Worker, recipe: Value| {
        worker
            .request(json!({"op":"render","path":path,"recipe":recipe,"size":32}))
            .1
    };
    let base = json!({"sharpen":10,"temperature":12,"hue":[25,25,25,25,25,25,25,25],"masks":[{"type":"radial","x":0.5,"y":0.5,"radius":0.4,"exposure":0.25}]});
    let initial = render(&mut worker, base.clone());
    for (k, v) in [
        ("turns", json!(2)),
        ("flip", json!(1)),
        ("sharpen", json!(100)),
        ("masks", json!([])),
        ("temperature", json!(90)),
        ("hue", json!([0, 0, 0, 0, 0, 0, 0, 0])),
        ("exposure", json!(-1)),
    ] {
        let mut next = base.clone();
        next[k] = v;
        let changed = render(&mut worker, next.clone());
        assert_ne!(initial, changed, "{k}");
        assert_eq!(changed, render(&mut Worker::new(), next));
        assert_eq!(initial, render(&mut worker, base.clone()));
    }
    image::RgbImage::new(60, 42).save(&path).unwrap();
    assert_ne!(initial, render(&mut worker, base));
}

#[test]
fn framing_recovery_and_safe_exports() {
    let mut worker = Worker::new();
    let tmp = tempfile::tempdir().unwrap();
    let src = tmp.path().join("café 雪.png");
    image::RgbImage::from_fn(32, 16, |x, y| image::Rgb([x as u8 * 6, y as u8 * 8, 30]))
        .save(&src)
        .unwrap();
    let original = std::fs::read(&src).unwrap();
    for invalid in [
        b"{".to_vec(),
        vec![255],
        vec![32; 1024 * 1024 + 5],
        json!({"op":"render","path":"relative.jpg"})
            .to_string()
            .into_bytes(),
    ] {
        assert!(worker.send(&invalid).0["error"].is_string());
    }
    let recipe = json!({"exposure":0.8,"turns":1,"crop":[0,0,1,0.75]});
    let (header, body) = worker.request(json!({"op":"thumb","path":src,"size":12,"recipe":recipe}));
    assert_eq!(
        (header["width"].as_u64(), header["height"].as_u64()),
        (Some(32), Some(16))
    );
    assert_eq!(
        image::load_from_memory(&body)
            .unwrap()
            .into_rgb8()
            .dimensions(),
        (8, 12)
    );
    let (_, rgba) = worker.request(json!({"op":"render","path":src,"size":800,"recipe":recipe}));
    for ext in ["jpg", "png", "tiff"] {
        let dst = tmp.path().join(format!("é雪.{ext}"));
        let req = json!({"op":"export","path":src,"output":dst,"size":0,"recipe":recipe});
        let (h, bytes) = worker.request(req.clone());
        assert_eq!(h, json!({"width":16,"height":24,"profile":"srgb"}));
        assert!(bytes.is_empty());
        let decoded = image::open(&dst).unwrap();
        if ext == "png" {
            assert_eq!(decoded.to_rgba8().into_raw(), rgba)
        }
        if ext == "tiff" {
            assert_eq!(decoded.color(), image::ColorType::Rgb16)
        }
        let before = std::fs::read(&dst).unwrap();
        assert!(worker.send(req.to_string().as_bytes()).0["error"].is_string());
        assert_eq!(std::fs::read(&dst).unwrap(), before);
    }
    assert_eq!(std::fs::read(&src).unwrap(), original);
    assert_eq!(std::fs::read_dir(tmp.path()).unwrap().count(), 4);
}

#[test]
fn profile_conversion_is_not_just_a_tag() {
    let mut worker = Worker::new();
    let tmp = tempfile::tempdir().unwrap();
    let src = tmp.path().join("red.png");
    image::RgbImage::from_pixel(64, 64, image::Rgb([225, 62, 38]))
        .save(&src)
        .unwrap();
    for ext in ["jpg", "png", "tiff"] {
        let dst = tmp.path().join(format!("p3.{ext}"));
        let (h, _) = worker
            .request(json!({"op":"export","path":src,"quality":100,"output":dst,"profile":"p3"}));
        assert_eq!(h["profile"], "p3");
        let raw = image::open(&dst).unwrap().to_rgb8().get_pixel(12, 12).0;
        assert!(raw[0] < 212 && raw[1] > 68 && raw[2] > 45, "{ext}: {raw:?}");
        let (info, _) = worker.request(json!({"op":"thumb","path":dst}));
        assert!(info["color"].as_str().unwrap().contains("ICC"), "{info}");
        let (_, rgba) = worker.request(json!({"op":"render","path":dst}));
        for (sample, original) in rgba[..3].iter().zip([225, 62, 38]) {
            assert!(sample.abs_diff(original) <= 3, "{ext}: {:?}", &rgba[..3]);
        }
    }
}

#[test]
fn inspection_uses_global_coordinates_and_filter_support() {
    let mut worker = Worker::new();
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("detail.png");
    image::RgbaImage::from_fn(760, 590, |x, y| {
        image::Rgba([x as u8, y as u8, (x ^ y) as u8, (x + y) as u8])
    })
    .save(&path)
    .unwrap();
    let recipe = json!({"crop":[0.1,0.2,0.9,0.95],"flip":1,"turns":1,"angle":-5.7,"distortion":26,"horizontal":30,"vertical":-32,"zoom":4,"grain":27,"vignette":65,"clarity":50,"denoise":14,"sharpen":35,"masks":[{"type":"brush","points":[[0.1,0.3],[0.6,0.5]],"radius":0.2,"feather":0.4,"exposure":1},{"type":"linear","x2":0.7,"y2":0.55,"temperature":-26}]});
    let (header, full) = worker.request(json!({"op":"render","path":path,"recipe":recipe}));
    let (overview, _) =
        worker.request(json!({"op":"render","path":path,"recipe":recipe,"size":160}));
    assert_eq!(overview["nativeWidth"], header["width"]);
    assert_eq!(overview["nativeHeight"], header["height"]);
    let stride = header["width"].as_u64().unwrap() as usize * 4;
    for [x, y, w, h] in [[100, 150, 200, 240], [0, 0, 50, 100], [420, 510, 52, 60]] {
        let (_, region) =
            worker.request(json!({"op":"render","path":path,"recipe":recipe,"region":[x,y,w,h]}));
        for row in 0..h {
            let start = (y + row) * stride + x * 4;
            assert!(
                full[start..start + w * 4]
                    .iter()
                    .zip(&region[row * w * 4..])
                    .all(|(a, b)| a.abs_diff(*b) <= 1)
            );
        }
    }
    assert!(
        worker
            .send(
                json!({"op":"render","path":path,"region":[1,2,4294967295u32,5]})
                    .to_string()
                    .as_bytes()
            )
            .0["error"]
            .is_string()
    );
}

fn measure(name: &str, count: usize, mut run: impl FnMut(usize)) {
    let mut timings = Vec::new();
    for i in 0..count {
        let start = Instant::now();
        run(i);
        timings.push(start.elapsed());
    }
    timings.sort();
    eprintln!(
        "{name} (n={count}): median {:?}, p95 {:?}",
        timings[count / 2],
        timings[(count * 95).div_ceil(100) - 1]
    );
}

#[test]
#[ignore = "Set PLUS2STOP_JPEGS to the public sample JPEG folder"]
fn public_samples() {
    let dir = std::env::var_os("PLUS2STOP_JPEGS").expect("PLUS2STOP_JPEGS");
    let mut sources: Vec<_> = std::fs::read_dir(dir)
        .unwrap()
        .map(|f| f.unwrap().path())
        .filter(|p| p.extension().is_some_and(|s| s.eq_ignore_ascii_case("jpg")))
        .collect();
    sources.sort();
    assert!(!sources.is_empty());
    let mut worker = Worker::new();
    measure("thumb 384", sources.len(), |i| {
        let (_, bytes) = worker.request(json!({"op":"thumb","path":sources[i],"size":384}));
        assert!(bytes.starts_with(&[255, 216]));
    });
    measure("cold render 1600", sources.len(), |i| {
        worker.request(json!({"op":"render","path":sources[i],"size":1600}));
    });
    let src = sources.last().unwrap();
    let simple = json!({"contrast":12,"highlights":-25,"shadows":16,"saturation":15,"vibrance":25,"temperature":8});
    let full = json!({
        "contrast":12,"highlights":-25,"shadows":16,"blacks":-10,"whites":12,"temperature":8,"tint":-5,"vibrance":25,"saturation":15,
        "clarity":15,"vignette":12,"grain":10,"sharpen":18,"denoise":22,"curve":[[0,0],[0.3,0.25],[0.7,0.78],[1,1]],
        "hue":[15,10,0,0,0,-25,0,0],"sat":[0,0,0,20,0,10,0,0],"lum":[0,0,0,0,-20,20,0,0],
        "masks":[{"type":"radial","x":0.5,"y":0.5,"radius":0.3,"feather":0.8,"exposure":0.4},
        {"type":"linear","x":0.4,"y":0.45,"x2":0.4,"y2":0.01,"exposure":-0.4},
        {"type":"brush","radius":0.05,"points":[[0.2,0.3],[0.4,0.5],[0.9,0.75]],"feather":0.5,"saturation":20}]
    });
    for (name, mut recipe) in [
        ("warm exposure", json!({})),
        ("warm basic", simple),
        ("warm full", full.clone()),
    ] {
        measure(name, 31, |i| {
            recipe["exposure"] = json!((i as f32 - 15.) / 25.);
            worker.request(json!({"op":"render","path":src,"size":1600,"recipe":recipe}));
        });
    }
    let tmp = tempfile::tempdir().unwrap();
    for ext in ["jpg", "png", "tiff"] {
        measure(&format!("full recipe size=0 export {ext}"), 5, |i| {
            worker.request(json!({"op":"export","path":src,"output":tmp.path().join(format!("{i}.{ext}")),"recipe":full}));
        });
    }
}

#[test]
#[ignore = "Set PLUS2STOP_RAW_SAMPLE to an absolute path to a real camera file"]
fn real_sensor() {
    let sample = std::env::var_os("PLUS2STOP_RAW_SAMPLE").expect("PLUS2STOP_RAW_SAMPLE");
    let src = Path::new(&sample);
    let dir = tempfile::tempdir().unwrap();
    let dst = dir.path().join("full.tif");
    let mut worker = Worker::new();
    let start = Instant::now();
    let (h, bytes) = worker.request(json!({"op":"thumb","path":src,"size":384}));
    assert!(h["camera"].is_string());
    assert!(bytes.starts_with(&[255, 216]));
    eprintln!("thumbnail {:?}: {h}", start.elapsed());
    let start = Instant::now();
    let (_, pixels) = worker.request(json!({"op":"render","path":src,"size":1600}));
    eprintln!("sensor preview {:?}", start.elapsed());
    let (_, edited) =
        worker.request(json!({"op":"render","path":src,"size":1600,"recipe":{"exposure":-1}}));
    assert_ne!(pixels, edited);
    if h["width"].as_u64().unwrap() >= 5200 {
        let recipe = json!({"contrast":9,"temperature":22,"vibrance":14,"vignette":18});
        for edge in [5200, 0] {
            measure(
                if edge == 0 {
                    "native 1280x900 pan"
                } else {
                    "old 5200 overview"
                },
                15,
                |i| {
                    let mut req = json!({"op":"render","path":src,"size":edge,"recipe":recipe});
                    if edge == 0 {
                        req["region"] = json!([100 + i * 80, 250, 1280, 900]);
                    }
                    worker.request(req);
                },
            );
        }
    }
    let start = Instant::now();
    let (out, _) = worker.request(json!({"op":"export","path":src,"output":dst,"size":0}));
    eprintln!("full TIFF {:?}: {out}", start.elapsed());
    assert_eq!((&out["width"], &out["height"]), (&h["width"], &h["height"]));
    let image = image::open(dst).unwrap();
    assert_eq!(image.color(), image::ColorType::Rgb16);
    assert!(image.width().max(image.height()) > 1600);
    // Sensor precision must not collapse to an 8-bit JPEG grid.
    let values = image.into_rgb16().into_raw();
    let mut used = [false; 65536];
    for &x in &values {
        used[x as usize] = true;
    }
    assert!(used.iter().filter(|&&x| x).count() > 4096);
}
