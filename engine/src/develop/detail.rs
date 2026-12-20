use super::{Frame, Pixel, Recipe, luma, norm};
use rayon::prelude::*;
use std::borrow::Cow;

// Running sums, truncated and renormalized at the image edges. Process
// columns in independent horizontal strips for contiguous memory accesses.
fn box_blur(src: &[f32], temp: &mut [f32], out: &mut [f32], w: usize, r: usize) {
    src.par_chunks(w)
        .zip(temp.par_chunks_mut(w))
        .for_each(|(line, dst)| {
            let mut sum = line[..r.min(w)].iter().sum::<f32>();
            for (x, value) in dst.iter_mut().enumerate() {
                if x + r < w {
                    sum += line[x + r];
                }
                if x > r {
                    sum -= line[x - r - 1];
                }
                *value = sum / ((x + r + 1).min(w) - x.saturating_sub(r)) as f32;
            }
        });
    let height = src.len() / w;
    const STRIP: usize = 64;
    out.par_chunks_mut(STRIP * w)
        .enumerate()
        .for_each(|(strip, dst)| {
            let start = STRIP * strip;
            let mut sum = vec![0.; w];
            let first = start.saturating_sub(r);
            let last = (start + r).min(height);
            for line in temp[first * w..last * w].chunks_exact(w) {
                for (s, v) in sum.iter_mut().zip(line) {
                    *s += v;
                }
            }
            for (row, line) in dst.chunks_exact_mut(w).enumerate() {
                let y = start + row;
                if y + r < height {
                    for (s, v) in sum.iter_mut().zip(&temp[(y + r) * w..]) {
                        *s += v;
                    }
                }
                if row != 0 && y > r {
                    for (s, v) in sum.iter_mut().zip(&temp[(y - r - 1) * w..]) {
                        *s -= v;
                    }
                }
                let inv = 1. / ((y + r + 1).min(height) - y.saturating_sub(r)) as f32;
                for (p, s) in line.iter_mut().zip(&sum) {
                    *p = s * inv;
                }
            }
        });
}
fn local_mean(src: &Frame) -> Vec<f32> {
    let width = src.width as usize;
    let radius = super::clarity_radius(src.area[2], src.area[3]) as usize;
    let mut values: Vec<_> = src.pixels.par_iter().map(|&p| luma(p)).collect();
    let mut temp = vec![0.; values.len()];
    let mut out = vec![0.; values.len()];
    box_blur(&values, &mut temp, &mut out, width, radius);
    box_blur(&out, &mut temp, &mut values, width, radius);
    values
}

fn smooth_pixel(
    src: &Frame,
    x: usize,
    y: usize,
    p: Pixel,
    denoise: f32,
    sharpen: f32,
    chroma: f32,
) -> Pixel {
    let w = src.width as usize;
    let h = src.height as usize;
    let mut sum = [0.; 3];
    let mut weight = 0.;
    let mut low = 0.;
    let mut total = 0.;
    let center = luma(p);
    let threshold = 1. / ((0.008 + center.max(0.) * 0.015) * denoise.max(chroma) + 0.0005);
    for row in y.saturating_sub(1)..=(y + 1).min(h - 1) {
        for col in x.saturating_sub(1)..=(x + 1).min(w - 1) {
            let q = src.pixels[row * w + col];
            let kernel = if x == col { 2. } else { 1. } * if y == row { 2. } else { 1. };
            let yy = luma(q);
            low += kernel * yy;
            total += kernel;
            if denoise > 0. || chroma > 0. {
                // Range-weighted Gaussian neighborhood: suppress chroma noise
                // while protecting strong luminance edges.
                let d = yy - center;
                let k = kernel / (1. + d * d * threshold * 20.);
                weight += k;
                for i in 0..3 {
                    sum[i] += q[i] * k;
                }
            }
        }
    }
    let detail = center - low / total;
    let amount = 1.9 * sharpen * detail / (1. + detail.abs() * 7.);
    let filtered = if denoise > 0. || chroma > 0. {
        let mean = sum.map(|v| v / weight);
        let delta = luma(mean) - center;
        std::array::from_fn(|i| {
            p[i] + (mean[i] - p[i]) * denoise + (mean[i] - p[i] - delta) * chroma * (1. - denoise)
        })
    } else {
        p
    };
    filtered.map(|v| (v + amount).max(0.))
}

pub(super) fn prepare<'a>(src: &'a Frame, r: &Recipe) -> Cow<'a, Frame> {
    let denoise = norm(r.denoise).max(0.);
    let sharpen = norm(r.sharpen).max(0.);
    let clarity = norm(r.clarity);
    let chroma = norm(r.chroma).max(0.);
    if [denoise, sharpen, clarity, chroma] == [0.; 4] {
        return Cow::Borrowed(src);
    }
    let blurred = (clarity != 0.).then(|| local_mean(src));
    let width = src.width as usize;
    let pixels = src
        .pixels
        .par_iter()
        .enumerate()
        .map(|(i, &p)| {
            let mut q = if denoise > 0. || sharpen > 0. || chroma > 0. {
                smooth_pixel(src, i % width, i / width, p, denoise, sharpen, chroma)
            } else {
                p
            };
            if let Some(mean) = &blurred {
                let l = luma(q);
                let delta = (l - mean[i]) / (l + mean[i] + 0.075);
                let scale = 1. + clarity * delta * 0.8;
                q = q.map(|v| v * scale);
            }
            q
        })
        .collect();
    Cow::Owned(Frame {
        color: src.color,
        area: src.area,
        sensor: src.sensor,
        alpha: src.alpha.clone(),
        width: src.width,
        height: src.height,
        pixels,
    })
}
