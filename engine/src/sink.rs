use crate::{Response, develop::Render};
use anyhow::{Context, Result, bail, ensure};
use image::{
    ExtendedColorType, ImageEncoder, ImageFormat,
    codecs::{jpeg::JpegEncoder, png::PngEncoder, tiff::TiffEncoder},
};
use rayon::prelude::*;
use serde_json::json;
use std::{
    io::{BufWriter, Write},
    path::PathBuf,
    sync::LazyLock,
};

pub(crate) fn srgb(linear: f32) -> f32 {
    if linear <= 0.0031308 {
        linear * 12.92
    } else {
        1.055 * linear.powf(1. / 2.4) - 0.055
    }
}
static LUT: LazyLock<Vec<u8>> = LazyLock::new(|| {
    (0..=65535)
        .map(|x| (srgb(x as f32 / 65535.) * 255.).round() as u8)
        .collect()
});
fn encode(x: f32) -> u8 {
    LUT[(x.clamp(0., 1.) * 65535. + 0.5) as usize]
}
#[derive(Clone, Copy, Default, serde::Deserialize, serde::Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Profile {
    #[default]
    Srgb,
    P3,
}
impl Profile {
    // D65 linear sRGB -> linear Display P3. Convert BEFORE clipping or
    // transfer encoding so extended-range edits can land inside the P3 gamut.
    fn convert(self, [r, g, b]: [f32; 3]) -> [f32; 3] {
        match self {
            Self::Srgb => [r, g, b],
            Self::P3 if r == g && g == b => [r, g, b],
            Self::P3 => [
                0.822462 * r + 0.177538 * g,
                0.0331942 * r + 0.9668058 * g,
                0.01708263 * r + 0.07239744 * g + 0.91051993 * b,
            ],
        }
    }
    fn icc(self) -> Result<Vec<u8>> {
        Ok(match self {
            Self::Srgb => moxcms::ColorProfile::new_srgb(),
            Self::P3 => moxcms::ColorProfile::new_display_p3(),
        }
        .encode()?)
    }
}
fn rgb(frame: &Render, profile: Profile) -> Vec<u8> {
    frame
        .src
        .pixels
        .par_iter()
        .enumerate()
        .map(|(i, &p)| {
            let q = profile.convert(frame.pixel(i, p));
            if let Some(alpha) = &frame.src.alpha {
                q.map(|v| encode(1. + (v - 1.) * alpha[i]))
            } else {
                q.map(encode)
            }
        })
        .collect::<Vec<_>>()
        .into_flattened()
}

pub fn jpeg(frame: &Render) -> Result<Vec<u8>> {
    let mut bytes = Vec::new();
    JpegEncoder::new_with_quality(&mut bytes, 87).encode(
        &rgb(frame, Profile::Srgb),
        frame.src.width,
        frame.src.height,
        ExtendedColorType::Rgb8,
    )?;
    Ok(bytes)
}

pub fn render(frame: &Render, region: Option<[u32; 4]>, warnings: bool) -> Response {
    let [x, y, width, height] = region.unwrap_or([0, 0, frame.src.width, frame.src.height]);
    let mut bytes = vec![0u8; (width * height) as usize * 4];
    let hist = bytes
        .par_chunks_mut(4 * width as usize)
        .enumerate()
        .map(|(row, dst)| {
            let start = (y as usize + row) * frame.src.width as usize + x as usize;
            let src = &frame.src.pixels[start..start + width as usize];
            let mut hist = [[0u32; 256]; 3];
            for (i, (out, p)) in dst.chunks_exact_mut(4).zip(src).enumerate() {
                let index = start + i;
                let p = frame.pixel(index, *p);
                let alpha = frame.src.alpha.as_ref().map_or(1., |a| a[index]);
                for c in 0..3 {
                    let channel = encode(p[c]);
                    hist[c][channel as usize] += 1;
                    // Flutter's rgba8888 expects premultiplied sRGB.
                    out[c] = if alpha == 1. {
                        channel
                    } else {
                        (channel as f32 * alpha + 0.5) as u8
                    };
                }
                out[3] = (alpha * 255. + 0.5) as u8;
                if warnings && alpha == 1. {
                    if out[..3].contains(&255) {
                        out[..3].copy_from_slice(&[255, 45, 55]);
                    } else if out[..3].iter().all(|&x| x <= 1) {
                        out[..3].copy_from_slice(&[25, 95, 255]);
                    }
                }
            }
            hist
        })
        .reduce(
            || [[0; 256]; 3],
            |mut a, b| {
                for c in 0..3 {
                    for i in 0..256 {
                        a[c][i] += b[c][i]
                    }
                }
                a
            },
        );
    (
        json!({"width":width,"height":height,"bytes":bytes.len(),"histogram":hist.each_ref().map(|h|h.as_slice())}),
        bytes,
    )
}

pub struct Destination {
    path: PathBuf,
    format: ImageFormat,
    quality: u8,
    profile: Profile,
}
impl Destination {
    pub fn new(path: PathBuf, quality: u8, profile: Profile) -> Result<Self> {
        ensure!(!path.try_exists()?, "Output already exists");
        let format = ImageFormat::from_path(&path)?;
        ensure!(
            matches!(
                format,
                ImageFormat::Jpeg | ImageFormat::Png | ImageFormat::Tiff
            ),
            "Choose JPEG, PNG or TIFF"
        );
        Ok(Self {
            path,
            format,
            quality,
            profile,
        })
    }
    pub fn export(self, frame: &Render) -> Result<Response> {
        let mut temp =
            tempfile::NamedTempFile::new_in(self.path.parent().context("Invalid destination")?)?;
        let (w, h) = (frame.src.width, frame.src.height);
        {
            let mut writer = BufWriter::new(temp.as_file_mut());
            let profile = self.profile.icc()?;
            match self.format {
                ImageFormat::Jpeg => {
                    let mut jpeg = JpegEncoder::new_with_quality(&mut writer, self.quality);
                    jpeg.set_icc_profile(profile)?;
                    jpeg.encode(&rgb(frame, self.profile), w, h, ExtendedColorType::Rgb8)?;
                }
                ImageFormat::Png => {
                    let mut png = PngEncoder::new(&mut writer);
                    png.set_icc_profile(profile)?;
                    if let Some(alpha) = &frame.src.alpha {
                        let data = frame
                            .src
                            .pixels
                            .par_iter()
                            .enumerate()
                            .map(|(i, &p)| {
                                let [r, g, b] = self.profile.convert(frame.pixel(i, p)).map(encode);
                                [r, g, b, (alpha[i] * 255. + 0.5) as u8]
                            })
                            .collect::<Vec<_>>();
                        png.write_image(data.as_flattened(), w, h, ExtendedColorType::Rgba8)?;
                    } else {
                        png.write_image(&rgb(frame, self.profile), w, h, ExtendedColorType::Rgb8)?;
                    }
                }
                ImageFormat::Tiff => {
                    let mut tiff = TiffEncoder::new(&mut writer);
                    tiff.set_icc_profile(profile)?;
                    let pixels = frame.src.pixels.par_iter().enumerate().map(|(i, &p)| {
                        self.profile
                            .convert(frame.pixel(i, p))
                            .map(|x| (srgb(x.clamp(0., 1.)) * 65535.).round() as u16)
                    });
                    if let Some(alpha) = &frame.src.alpha {
                        let data = pixels
                            .zip(alpha.par_iter())
                            .map(|([r, g, b], &a)| [r, g, b, (a * 65535. + 0.5) as u16])
                            .collect::<Vec<_>>();
                        tiff.write_image(
                            bytemuck::cast_slice(&data),
                            w,
                            h,
                            ExtendedColorType::Rgba16,
                        )?;
                    } else {
                        let data = pixels.collect::<Vec<_>>();
                        tiff.write_image(
                            bytemuck::cast_slice(&data),
                            w,
                            h,
                            ExtendedColorType::Rgb16,
                        )?;
                    }
                }
                _ => bail!("Invalid destination format"),
            }
            writer.flush()?;
        }
        temp.as_file().sync_all()?;
        temp.persist_noclobber(self.path)?;
        Ok((json!({"width":w,"height":h,"profile":self.profile}), vec![]))
    }
}
