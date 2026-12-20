//! The embedded JPEG is used only for browsing; it is never put into the
//! render cache. All development starts from floating-point sensor samples.
use super::{Frame, Geometry, Recipe, Response, sink};
use anyhow::{Context, Result, bail, ensure};
use rawler::{
    RawImage,
    decoders::{RawMetadata, supported_extensions},
    imgop::develop::{Intermediate, ProcessingStep, RawDevelop},
    rawsource::RawSource,
};
use serde_json::{Value, json};
use std::path::Path;

pub(super) fn supports(path: &Path) -> bool {
    path.extension()
        .and_then(|ext| ext.to_str())
        .is_some_and(|s| {
            supported_extensions()
                .iter()
                .any(|x| x.eq_ignore_ascii_case(s))
        })
}
fn orientation(raw: &RawImage, md: Option<&RawMetadata>) -> u16 {
    md.and_then(|m| m.exif.orientation)
        .filter(|o| (1..=8).contains(o))
        .unwrap_or_else(|| raw.orientation.to_u16())
}
fn check(raw: &RawImage) -> Result<()> {
    ensure!(
        raw.width <= 65535
            && raw.height <= 65535
            && (1..=110_000_000).contains(&(raw.width * raw.height)),
        "Invalid RAW dimensions or image exceeds 110 megapixels"
    );
    Ok(())
}
pub(super) fn decode(path: &Path) -> Result<Frame> {
    let source = RawSource::new(path)?;
    let decoder = rawler::get_decoder(&source).context("Cannot identify RAW camera")?;
    let params = Default::default();
    let raw = decoder
        .raw_image(&source, &params, false)
        .context("Cannot decode RAW sensor pixels")?;
    check(&raw)?;
    let orientation = orientation(&raw, decoder.raw_metadata(&source, &params).ok().as_ref());
    let mut dev = RawDevelop::default();
    // Retain the calibrated linear result and values above diffuse white.
    dev.steps.retain(|step| *step != ProcessingStep::SRgb);
    let result = dev.develop_intermediate(&raw)?;
    let dim = result.dim();
    let pixels = match result {
        Intermediate::Monochrome(mono) => mono.data.into_iter().map(|v| [v; 3]).collect(),
        Intermediate::ThreeColor(rgb) => rgb.data,
        Intermediate::FourColor(_) => bail!("No RGB calibration for this sensor"),
    };
    ensure!(
        !pixels.is_empty() && dim.w * dim.h == pixels.len(),
        "Invalid RAW development dimensions"
    );
    let frame = Frame {
        color: "Camera RAW",
        area: [0, 0, dim.w as u32, dim.h as u32],
        sensor: true,
        alpha: None,
        width: dim.w as u32,
        height: dim.h as u32,
        pixels,
    };
    let mut recipe = Recipe::default();
    (recipe.turns, recipe.flip) = match orientation {
        2 => (0, 1),
        3 => (2, 0),
        4 => (2, 1),
        5 => (3, 1),
        6 => (1, 0),
        7 => (1, 1),
        8 => (3, 0),
        _ => return Ok(frame),
    };
    Ok(Geometry::new(&frame, 0, &recipe).sample(&frame))
}

pub(super) fn metadata(path: &Path) -> Result<Value> {
    let source = RawSource::new(path)?;
    Ok(tags(
        rawler::get_decoder(&source)?.raw_metadata(&source, &Default::default())?,
    ))
}

fn tags(md: RawMetadata) -> Value {
    let mut header = json!({});
    let camera = if md.model.to_lowercase().starts_with(&md.make.to_lowercase()) {
        md.model
    } else {
        format!("{} {}", md.make, md.model)
    };
    let exif = md.exif;
    for (key, value) in [
        ("camera", Some(camera)),
        ("lens", exif.lens_model),
        (
            "iso",
            exif.iso_speed
                .or(exif.iso_speed_ratings.map(u32::from))
                .map(|v| v.to_string()),
        ),
        (
            "aperture",
            exif.fnumber
                .filter(|v| v.d > 0)
                .map(|v| v.as_f32().to_string()),
        ),
        (
            "shutter",
            exif.exposure_time
                .filter(|v| v.d > 0 && v.n > 0)
                .map(|v| super::shutter(v.as_f32())),
        ),
        (
            "taken",
            exif.date_time_original.and_then(|s| super::iso_date(&s)),
        ),
    ] {
        if let Some(v) = value.filter(|s| !s.trim().is_empty()) {
            header[key] = json!(v.trim());
        }
    }
    header
}

pub(super) fn thumb(path: &Path, size: u32) -> Result<Option<Response>> {
    let source = RawSource::new(path)?;
    let decoder = rawler::get_decoder(&source)?;
    let params = Default::default();
    let raw = decoder.raw_image(&source, &params, true)?;
    check(&raw)?;
    if raw.fuji_rotation_width.is_some() {
        return Ok(None);
    }
    let md = decoder.raw_metadata(&source, &params).ok();
    let orientation = orientation(&raw, md.as_ref());
    let mut header = md.map(tags).unwrap_or_else(|| json!({}));
    let Some(mut img) = decoder
        .preview_image(&source, &params)
        .ok()
        .flatten()
        .or_else(|| decoder.thumbnail_image(&source, &params).ok().flatten())
    else {
        return Ok(None);
    };
    let dim = raw
        .crop_area
        .or(raw.active_area)
        .map(|r| r.d)
        .unwrap_or_else(|| raw.dim());
    let (w, h) = if (5..=8).contains(&orientation) {
        (dim.h, dim.w)
    } else {
        (dim.w, dim.h)
    };
    if let Some(op) = image::metadata::Orientation::from_exif(orientation as u8) {
        img.apply_orientation(op);
    }
    let img = if img.width().max(img.height()) > size {
        img.thumbnail(size, size)
    } else {
        img
    };
    let bytes = sink::jpeg(&super::Render::new(
        super::Cow::Owned(super::from_raster(img, None)?),
        &Recipe::default(),
    ))?;
    header["width"] = json!(w);
    header["height"] = json!(h);
    header["bytes"] = json!(bytes.len());
    Ok(Some((header, bytes)))
}
