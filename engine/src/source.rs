mod color;
mod neutral;
mod optics;
mod raw;
use crate::{
    Response,
    develop::{self, LocalKey, Recipe, Render},
    sink,
};
use anyhow::{Context, Result, ensure};
use image::{DynamicImage, ImageDecoder, ImageReader};
use rayon::prelude::*;
use serde_json::json;
use std::borrow::Cow;
use std::{
    fs,
    path::{Path, PathBuf},
    sync::{Arc, LazyLock},
    time::SystemTime,
};

#[derive(Clone)]
pub struct Frame {
    pub color: &'static str,
    // Origin and full dimensions in processed space, including tile support.
    pub area: [u32; 4],
    pub sensor: bool,
    pub alpha: Option<Arc<Vec<f32>>>,
    pub width: u32,
    pub height: u32,
    pub pixels: Vec<[f32; 3]>,
}
#[derive(PartialEq, Clone)]
struct Identity {
    path: PathBuf,
    len: u64,
    modified: SystemTime,
    created: Option<SystemTime>,
}
#[derive(Default)]
pub struct Cache {
    input: Option<(Identity, Frame)>,
    verified: Option<(Identity, String)>,
    preview: Option<(Geometry, Frame)>,
    proof: Option<(Geometry, Frame)>,
    audition: Option<(Geometry, Frame)>,
    prepared: Option<(Geometry, LocalKey, Frame)>,
}

impl Identity {
    fn from_info(path: &Path, info: fs::Metadata) -> Result<Self> {
        ensure!(
            info.is_file() && info.len() <= 1024 * 1024 * 1024,
            "Expected a local image up to 1 GiB"
        );
        Ok(Self {
            path: path.to_path_buf(),
            len: info.len(),
            modified: info.modified()?,
            created: info.created().ok(),
        })
    }
}
impl Cache {
    pub fn verify(
        &mut self,
        path: &Path,
        expected: Option<&str>,
        interactive: bool,
    ) -> Result<(fs::File, String)> {
        use sha2::{Digest, Sha256};
        let mut options = fs::OpenOptions::new();
        options.read(true);
        #[cfg(windows)]
        {
            use std::os::windows::fs::OpenOptionsExt;
            options.share_mode(1); // FILE_SHARE_READ: deny writes and rename during this request.
        }
        let mut file = options.open(path).context("Cannot open original")?;
        let key = Identity::from_info(path, file.metadata()?)?;
        let prior = self
            .verified
            .as_ref()
            .filter(|(id, _)| *id == key)
            .map(|(_, d)| d);
        let digest = if let Some(d) =
            prior.filter(|_| interactive && self.input.as_ref().is_some_and(|(id, _)| *id == key))
        {
            d.clone()
        } else {
            let mut sha = Sha256::new();
            std::io::copy(&mut file, &mut sha)?;
            format!("{:x}", sha.finalize())
        };
        if prior != Some(&digest) {
            self.input = None;
            self.preview = None;
            self.prepared = None;
        }
        self.verified = Some((key, digest.clone()));
        ensure!(
            expected.is_none_or(|s| s == digest),
            "Original bytes differ from the catalog. Locate the matching original."
        );
        Ok((file, digest))
    }
    fn load(&mut self, path: &Path) -> Result<()> {
        let key = Identity::from_info(path, fs::metadata(path).context("Cannot open original")?)?;
        if self.input.as_ref().is_none_or(|(id, _)| *id != key) {
            self.preview = None;
            self.prepared = None;
            self.input = None;
            self.proof = None;
            self.audition = None;
            self.input = Some((key, decode(path)?));
        }
        Ok(())
    }
    pub fn preview(
        &mut self,
        path: &Path,
        size: u32,
        recipe: &Recipe,
        region: Option<[u32; 4]>,
        warnings: bool,
    ) -> Result<Response> {
        self.load(path)?;
        let src = &self.input.as_ref().unwrap().1;
        let mut geo = Geometry::new(src, 0, recipe);
        let (w, h) = (geo.width, geo.height);
        let (mut meta, bytes) = if let Some([x, y, tw, th]) = region {
            ensure!(
                size == 0 && tw > 0 && th > 0 && x < w && y < h && tw <= w - x && th <= h - y,
                "Invalid inspection region"
            );
            let pad = recipe.padding(w, h);
            let (left, top) = (x.saturating_sub(pad), y.saturating_sub(pad));
            geo.x += left;
            geo.y += top;
            geo.w = (x + tw + pad).min(w) - left;
            geo.h = (y + th + pad).min(h) - top;
            geo.width = geo.w;
            geo.height = geo.h;
            let mut tile = geo.sample(src);
            tile.area = [left, top, w, h];
            let frame = Render::new(develop::prepare(&tile, recipe), recipe);
            sink::render(&frame, Some([x - left, y - top, tw, th]), warnings)
        } else if size == 960 && recipe.has_look() {
            // A single fit audition frame (<=10.55 MiB). Reuse the sensor
            // projection without evicting the committed 2K canvas or proofs.
            let key = Geometry::new(src, size, recipe);
            if self.audition.as_ref().is_none_or(|(g, _)| *g != key) {
                self.audition = Some((key, key.sample(src)));
            }
            let frame = &self.audition.as_ref().unwrap().1;
            sink::render(
                &Render::new(develop::prepare(frame, recipe), recipe),
                None,
                warnings,
            )
        } else {
            sink::render(&self.render(path, size, recipe)?, None, warnings)
        };
        meta["sensor"] = json!(self.input.as_ref().unwrap().1.sensor);
        meta["nativeWidth"] = json!(w);
        meta["nativeHeight"] = json!(h);
        Ok((meta, bytes))
    }
    pub fn render(&mut self, path: &Path, size: u32, recipe: &Recipe) -> Result<Render<'_>> {
        self.load(path)?;
        let src = &self.input.as_ref().unwrap().1;
        let geo = Geometry::new(src, size, recipe);
        let preview = if geo.identity(src) {
            src
        } else {
            if self.preview.as_ref().is_none_or(|(g, _)| *g != geo) {
                self.preview = None;
                self.preview = Some((geo, geo.sample(src)));
            }
            &self.preview.as_ref().unwrap().1
        };
        // One prepared interactive frame (at most 48 MB), keyed separately
        // so color/tone changes reuse unchanged detail and stroke work.
        if self
            .prepared
            .as_ref()
            .is_none_or(|(g, key, _)| *g != geo || !key.matches(recipe))
        {
            self.prepared = None;
            match develop::prepare(preview, recipe) {
                Cow::Owned(frame) if frame.pixels.len() <= 4_000_000 => {
                    self.prepared = Some((geo, LocalKey::new(recipe), frame))
                }
                frame => return Ok(Render::new(frame, recipe)),
            }
        }
        Ok(Render::new(
            Cow::Borrowed(&self.prepared.as_ref().unwrap().2),
            recipe,
        ))
    }
    // Interactive proofs share the verified camera decode without evicting the
    // canvas geometry, touching EXIF again, or doing a lossy JPEG round trip.
    pub fn proof(&mut self, path: &Path, size: u32, recipe: &Recipe) -> Result<Response> {
        self.load(path)?;
        let src = &self.input.as_ref().unwrap().1;
        let geo = Geometry::new(src, size, recipe);
        if self.proof.as_ref().is_none_or(|(g, _)| *g != geo) {
            self.proof = Some((geo, geo.sample(src)));
        }
        let frame = &self.proof.as_ref().unwrap().1;
        Ok(sink::render(
            &Render::new(develop::prepare(frame, recipe), recipe),
            None,
            false,
        ))
    }
    pub fn thumb(&mut self, path: &Path, recipe: Option<&Recipe>, size: u32) -> Result<Response> {
        if recipe.is_none()
            && raw::supports(path)
            && fs::metadata(path).is_ok_and(|m| m.is_file() && m.len() <= 1024 * 1024 * 1024)
        {
            // Some decoders do not implement dummy decode / preview extraction.
            // A broken embedded JPEG should not prevent full sensor development.
            if let Ok(Ok(Some((mut header, bytes)))) =
                std::panic::catch_unwind(|| raw::thumb(path, size))
            {
                header["color"] = json!("Camera RAW");
                return Ok((header, bytes));
            }
        }
        let default = Recipe::default();
        let recipe = recipe.unwrap_or(&default);
        let bytes = sink::jpeg(&self.render(path, size, recipe)?)?;
        let src = &self.input.as_ref().unwrap().1;
        let mut header = if raw::supports(path) {
            raw::metadata(path).unwrap_or_else(|_| json!({}))
        } else {
            json!({})
        };
        if header.get("camera").is_none() {
            metadata(path, &mut header);
        }
        header["color"] = json!(src.color);
        header["width"] = json!(src.width);
        header["height"] = json!(src.height);
        header["bytes"] = json!(bytes.len());
        Ok((header, bytes))
    }
}

fn iso_date(s: &str) -> Option<String> {
    let s = s.trim().replacen(':', "-", 2).replacen(' ', "T", 1);
    (s.len() == 19
        && s.as_bytes()
            .iter()
            .zip(b"0000-00-00T00:00:00")
            .all(|(v, t)| {
                if *t == b'0' {
                    v.is_ascii_digit()
                } else {
                    v == t
                }
            }))
    .then_some(s)
}
fn shutter(t: f32) -> String {
    if t < 0.5 {
        format!("1/{:.0}", t.recip())
    } else {
        t.to_string()
    }
}
fn metadata(path: &Path, header: &mut serde_json::Value) {
    use exif::{In, Tag, Value};
    let Ok(file) = fs::File::open(path) else {
        return;
    };
    let Ok(tags) = exif::Reader::new().read_from_container(&mut std::io::BufReader::new(file))
    else {
        return;
    };
    for (key, tag) in [
        ("camera", Tag::Model),
        ("lens", Tag::LensModel),
        ("iso", Tag::PhotographicSensitivity),
        ("aperture", Tag::FNumber),
        ("shutter", Tag::ExposureTime),
        ("taken", Tag::DateTimeOriginal),
    ] {
        if let Some(field) = tags.get_field(tag, In::PRIMARY) {
            let mut s = match &field.value {
                Value::Ascii(v) if !v.is_empty() => {
                    String::from_utf8_lossy(&v[0]).trim().to_string()
                }
                Value::Rational(v) if !v.is_empty() && v[0].denom > 0 => {
                    let x = v[0].to_f32();
                    if key == "shutter" && x > 0. {
                        shutter(x)
                    } else {
                        x.to_string()
                    }
                }
                _ => field.display_value().to_string(),
            };
            if key == "taken" {
                let Some(date) = iso_date(&s) else { continue };
                s = date;
            }
            if !s.is_empty() {
                header[key] = json!(s);
            }
        }
    }
}
pub(crate) fn linear(x: f32) -> f32 {
    if x <= 0.04045 {
        x / 12.92
    } else {
        ((x + 0.055) / 1.055).powf(2.4)
    }
}
static DECODE: LazyLock<[f32; 256]> =
    LazyLock::new(|| std::array::from_fn(|i| linear(i as f32 / 255.)));
fn decode(path: &Path) -> Result<Frame> {
    if raw::supports(path) {
        return raw::decode(path);
    }
    let mut reader = ImageReader::open(path)?.with_guessed_format()?;
    let mut limits = image::Limits::default();
    limits.max_image_width = Some(65535);
    limits.max_image_height = Some(65535);
    reader.limits(limits);
    let is_tiff = reader.format() == Some(image::ImageFormat::Tiff);
    let mut decoder = reader.into_decoder()?;
    let (w, h) = decoder.dimensions();
    ensure!(
        (1..=110_000_000).contains(&(w as u64 * h as u64)),
        "Image exceeds 110 megapixels"
    );
    let orientation = decoder.orientation()?;
    // image's TIFF wrapper caps tag decoding by the pixel buffer size.
    // A perfectly valid ICC field can be larger than a small image.
    let profile = if is_tiff && decoder.total_bytes() < 1024 * 1024 {
        tiff::decoder::Decoder::new(std::io::BufReader::new(fs::File::open(path)?))
            .ok()
            .and_then(|mut d| d.get_tag_u8_vec(tiff::tags::Tag::IccProfile).ok())
    } else {
        decoder.icc_profile().ok().flatten()
    };
    let mut img = DynamicImage::from_decoder(decoder)?;
    img.apply_orientation(orientation);
    from_raster(img, profile.as_deref())
}
fn from_raster(img: DynamicImage, icc: Option<&[u8]>) -> Result<Frame> {
    let (width, height) = (img.width(), img.height());
    let alpha = color::alpha(&img).map(Arc::new);
    let transform = icc.and_then(color::transform);
    let color = match (icc, &transform) {
        (_, Some(_)) => "RGB ICC",
        (Some(_), None) => "Unsupported ICC · assumed sRGB",
        _ if matches!(
            img,
            DynamicImage::ImageRgb32F(_) | DynamicImage::ImageRgba32F(_)
        ) =>
        {
            "Linear RGB"
        }
        _ => "Untagged · assumed sRGB",
    };
    let pixels = if let Some(transform) = transform {
        color::convert(img, transform)?
    } else {
        match img {
            DynamicImage::ImageRgb8(data) => data
                .as_raw()
                .par_chunks_exact(3)
                .map(|p| {
                    [
                        DECODE[p[0] as usize],
                        DECODE[p[1] as usize],
                        DECODE[p[2] as usize],
                    ]
                })
                .collect(),
            DynamicImage::ImageRgb32F(data) => data
                .as_raw()
                .par_chunks_exact(3)
                .map(|p| [p[0], p[1], p[2]])
                .collect(),
            DynamicImage::ImageRgba32F(data) => data
                .as_raw()
                .par_chunks_exact(4)
                .map(|p| [p[0], p[1], p[2]])
                .collect(),
            other => other
                .into_rgb32f()
                .as_raw()
                .par_chunks_exact(3)
                .map(|p| [linear(p[0]), linear(p[1]), linear(p[2])])
                .collect(),
        }
    };
    Ok(Frame {
        color,
        area: [0, 0, width, height],
        sensor: false,
        alpha,
        width,
        height,
        pixels,
    })
}

#[derive(Clone, Copy, PartialEq)]
struct Geometry {
    lens: Option<optics::Lens>,
    turns: i32,
    flip: bool,
    x: u32,
    y: u32,
    w: u32,
    h: u32,
    width: u32,
    height: u32,
}
impl Geometry {
    fn new(src: &Frame, size: u32, r: &Recipe) -> Self {
        let turns = r.turns.clamp(0, 3);
        let (w, h) = if turns % 2 == 0 {
            (src.width, src.height)
        } else {
            (src.height, src.width)
        };
        let lens = optics::Lens::new(w, h, r);
        let [l, t, right, b] = r.crop.unwrap_or([0., 0., 1., 1.]);
        let pos = |x: f32, n: u32| (x.clamp(0., 1.) * n as f32).round() as u32;
        let x = pos(l, w).min(w - 1);
        let y = pos(t, h).min(h - 1);
        let w = pos(right, w).max(x + 1) - x;
        let h = pos(b, h).max(y + 1) - y;
        let scale = if size == 0 {
            1.
        } else {
            (size as f64 / w.max(h) as f64).min(1.)
        };
        let fit = |n: u32| ((n as f64 * scale).round() as u32).max(1);
        Self {
            lens,
            turns,
            flip: r.flip > 0,
            x,
            y,
            w,
            h,
            width: fit(w),
            height: fit(h),
        }
    }
    fn identity(self, src: &Frame) -> bool {
        self.lens.is_none()
            && !self.flip
            && self.turns == 0
            && self.width == src.width
            && self.height == src.height
    }
    fn index(self, src: &Frame, x: u32, y: u32) -> usize {
        let (x, y) = (self.x + x, self.y + y);
        let (x, y) = match self.turns {
            1 => (y, src.height - 1 - x),
            2 => (src.width - 1 - x, src.height - 1 - y),
            3 => (src.width - 1 - y, x),
            _ => (x, y),
        };
        let x = if self.flip { src.width - 1 - x } else { x };
        (y * src.width + x) as usize
    }
    // Integrate exact source-pixel coverage in linear light, even for
    // non-integer scale ratios. Never resample outside the crop.
    fn sample(self, src: &Frame) -> Frame {
        let width = self.width;
        let height = self.height;
        let mut pixels = vec![[0.; 3]; (width * height) as usize];
        let xs = intervals(self.w, width);
        let ys = intervals(self.h, height);
        let mut alpha = src.alpha.as_ref().map(|_| vec![0.; pixels.len()]);
        let sample_row =
            |(row, dst, mut out_alpha): (usize, &mut [[f32; 3]], Option<&mut [f32]>)| {
                let (t, b) = ys[row];
                for (col, p) in dst.iter_mut().enumerate() {
                    if let Some(lens) = self.lens {
                        let (color, a) = lens.pixel(self, src, col as u32, row as u32);
                        *p = color;
                        if let Some(out) = &mut out_alpha {
                            out[col] = a;
                        }
                        continue;
                    }
                    if self.w == width && self.h == height {
                        let i = self.index(src, col as u32, row as u32);
                        *p = src.pixels[i];
                        if let (Some(out), Some(a)) = (&mut out_alpha, &src.alpha) {
                            out[col] = a[i];
                        }
                        continue;
                    }
                    let (l, r) = xs[col];
                    let mut coverage = 0.;
                    for y in t as u32..b.ceil() as u32 {
                        let dy = b.min((y + 1) as f32) - t.max(y as f32);
                        for x in l as u32..r.ceil() as u32 {
                            let dx = r.min((x + 1) as f32) - l.max(x as f32);
                            let index = self.index(src, x, y);
                            let q = src.pixels[index];
                            let weight = dx * dy * src.alpha.as_ref().map_or(1., |a| a[index]);
                            coverage += weight;
                            for i in 0..3 {
                                p[i] += q[i] * weight;
                            }
                        }
                    }
                    if let Some(out) = &mut out_alpha {
                        out[col] = (coverage / ((r - l) * (b - t))).clamp(0., 1.);
                    }
                    let k = coverage.max(1e-15).recip();
                    *p = p.map(|v| v * k);
                }
            };
        let rows = pixels.par_chunks_mut(width as usize).enumerate();
        if let Some(out) = &mut alpha {
            rows.zip(out.par_chunks_mut(width as usize))
                .for_each(|((y, row), a)| sample_row((y, row, Some(a))));
        } else {
            rows.for_each(|(y, row)| sample_row((y, row, None)));
        }
        Frame {
            color: src.color,
            area: [0, 0, width, height],
            sensor: src.sensor,
            alpha: alpha.map(Arc::new),
            width,
            height,
            pixels,
        }
    }
}
fn intervals(src: u32, dst: u32) -> Vec<(f32, f32)> {
    let pos = |i: u32| (i as f64 * src as f64 / dst as f64) as f32;
    (0..dst).map(|i| (pos(i), pos(i + 1))).collect()
}
