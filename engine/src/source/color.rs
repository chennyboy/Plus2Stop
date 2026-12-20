//! Raster profiles are interpreted exactly once, before resize and editing.
use anyhow::Result;
use image::DynamicImage;
use moxcms::{ColorProfile, DataColorSpace, Layout, ToneReprCurve, TransformF32Executor};
use rayon::prelude::*;
use std::sync::Arc;

pub(super) fn alpha(img: &DynamicImage) -> Option<Vec<f32>> {
    use DynamicImage::*;
    let alpha: Vec<f32> = match img {
        ImageRgba8(p) => p
            .as_raw()
            .par_chunks_exact(4)
            .map(|q| q[3] as f32 / 255.)
            .collect(),
        ImageRgba16(p) => p
            .as_raw()
            .par_chunks_exact(4)
            .map(|q| q[3] as f32 / 65535.)
            .collect(),
        ImageLumaA8(p) => p
            .as_raw()
            .par_chunks_exact(2)
            .map(|q| q[1] as f32 / 255.)
            .collect(),
        ImageLumaA16(p) => p
            .as_raw()
            .par_chunks_exact(2)
            .map(|q| q[1] as f32 / 65535.)
            .collect(),
        ImageRgba32F(p) => p
            .as_raw()
            .par_chunks_exact(4)
            .map(|q| q[3].clamp(0., 1.))
            .collect(),
        _ => return None,
    };
    alpha.iter().any(|&x| x < 1.).then_some(alpha)
}

pub(super) fn transform(bytes: &[u8]) -> Option<Arc<TransformF32Executor>> {
    let profile = ColorProfile::new_from_slice(bytes).ok()?;
    if profile.color_space != DataColorSpace::Rgb {
        return None;
    }
    let mut linear = ColorProfile::new_srgb();
    let identity = Some(ToneReprCurve::Parametric(vec![1.]));
    linear.red_trc = identity.clone();
    linear.green_trc = identity.clone();
    linear.blue_trc = identity;
    linear.cicp = None;
    profile
        .create_transform_f32(Layout::Rgb, &linear, Layout::Rgb, Default::default())
        .ok()
}
pub(super) fn convert(
    img: DynamicImage,
    transform: Arc<TransformF32Executor>,
) -> Result<Vec<[f32; 3]>> {
    // Keep the source in its packed layout for the common JPEG case. CMS
    // transform and scratch storage are reused over multiple tiles.
    const TILE: usize = 4096;
    let mut out = vec![[0.; 3]; img.width() as usize * img.height() as usize];
    if let DynamicImage::ImageRgb8(p) = img {
        out.par_chunks_mut(TILE)
            .zip(p.as_raw().par_chunks(TILE * 3))
            .try_for_each_init(
                || vec![0.; TILE * 3],
                |scratch, (dst, src)| {
                    for (d, &s) in scratch.iter_mut().zip(src) {
                        *d = s as f32 / 255.;
                    }
                    transform.transform(&scratch[..src.len()], dst.as_flattened_mut())
                },
            )?;
    } else {
        let p = img.into_rgb32f();
        out.par_chunks_mut(TILE)
            .zip(p.as_raw().par_chunks(TILE * 3))
            .try_for_each(|(dst, src)| transform.transform(src, dst.as_flattened_mut()))?;
    }
    Ok(out)
}
