use super::{Pixel, Recipe, norm, smooth, unit};
use crate::{sink::srgb, source::linear};

// Blend in linear light. Endpoints bypass this operation for exact identity.
pub(super) fn blend(base: Pixel, target: Pixel, amount: f32) -> Pixel {
    std::array::from_fn(|i| base[i] + (target[i] - base[i]) * amount)
}

// A monotone cubic through the display-domain control points. Zero tangents
// at local extrema avoid the overshoot of an unconstrained cubic spline.
struct Curve {
    points: Vec<[f32; 2]>,
    slopes: Vec<f32>,
}
impl Curve {
    fn new(input: &[[f32; 2]]) -> Option<Self> {
        if input.iter().all(|[x, y]| x == y) {
            return None;
        }
        let mut points: Vec<_> = input.iter().map(|p| p.map(unit)).collect();
        points.sort_by(|a, b| a[0].total_cmp(&b[0]));
        points.dedup_by(|a, b| (a[0] - b[0]).abs() < 1e-6);
        if points[0][0] > 0. {
            points.insert(0, [0., 0.]);
        }
        if points.last().unwrap()[0] < 1. {
            points.push([1., 1.]);
        }
        let secants: Vec<_> = points
            .windows(2)
            .map(|v| (v[1][1] - v[0][1]) / (v[1][0] - v[0][0]))
            .collect();
        let mut slopes = vec![secants[0]];
        for pair in secants.windows(2) {
            let (a, b) = (pair[0], pair[1]);
            slopes.push(if a * b <= 0. {
                0.
            } else {
                2. * a * b / (a + b)
            });
        }
        slopes.push(*secants.last().unwrap());
        Some(Self { points, slopes })
    }
    fn sample(&self, x: f32) -> f32 {
        let i = self
            .points
            .partition_point(|p| p[0] < x)
            .clamp(1, self.points.len() - 1);
        let [x0, y0] = self.points[i - 1];
        let [x1, y1] = self.points[i];
        let h = x1 - x0;
        let t = unit((x - x0) / h);
        y0 + (y1 - y0) * smooth(t)
            + h * t * (1. - t) * ((1. - t) * self.slopes[i - 1] - t * self.slopes[i])
    }
}

// Map display-domain per-channel curves after the shoulder. Preserve
// out-of-range headroom for the output boundary and avoid powf per pixel.
pub(super) struct Channels([Option<Vec<f32>>; 3]);
impl Channels {
    pub fn new(r: &Recipe) -> Option<Self> {
        let tables = [&r.red, &r.green, &r.blue].map(|points| {
            Curve::new(points).map(|curve| {
                (0..=4096)
                    .map(|i| {
                        let t = i as f32 / 4096.;
                        linear(curve.sample(srgb(t * t)))
                    })
                    .collect()
            })
        });
        tables.iter().any(Option::is_some).then_some(Self(tables))
    }
    pub fn apply(&self, p: Pixel) -> Pixel {
        std::array::from_fn(|i| match &self.0[i] {
            None => p[i],
            Some(table) => {
                let x = unit(p[i]).sqrt() * 4096.;
                let j = (x as usize).min(4095);
                table[j] + (table[j + 1] - table[j]) * (x - j as f32) + (p[i] - 1.).max(0.)
            }
        })
    }
}

// The lookup grid is quadratic in linear luminance, concentrating precision
// where it matters in deep shadows. Interpolate to retain 16-bit accuracy.
const SCALE: f32 = 2048.;
pub(super) struct Tone(Vec<f32>);
impl Tone {
    pub fn new(r: &Recipe) -> Option<Self> {
        let [contrast, highlights, shadows, whites, blacks] =
            [r.contrast, r.highlights, r.shadows, r.whites, r.blacks].map(norm);
        let curve = Curve::new(&r.curve);
        if curve.is_none()
            && [contrast, highlights, shadows, whites, blacks]
                .iter()
                .all(|&x| x == 0.)
        {
            return None;
        }
        let values = (0..=4096)
            .map(|index| {
                let t = index as f32 / SCALE;
                let y = t * t;
                let toe = 1. - smooth(t / 0.35);
                let dark = 1. - smooth((t - 0.1) / 0.57);
                let light = smooth((t - 0.38) / 0.53);
                let shoulder = smooth((t - 0.65) / 0.4);
                let ev = 1.5 * shadows * dark + 1.15 * highlights * light + whites * shoulder;
                let base = (y + 0.032 * blacks * toe).max(0.);
                let adjusted = base * (base.max(1e-6) / 0.18).powf(0.45 * contrast) * ev.exp2();
                match &curve {
                    None => adjusted,
                    Some(c) => linear(c.sample(srgb(adjusted.min(1.)))) + (adjusted - 1.).max(0.),
                }
            })
            .collect();
        Some(Self(values))
    }
    pub fn apply(&self, p: Pixel, y: f32) -> Pixel {
        let x = (y.sqrt() * SCALE).min(4096.);
        let i = (x as usize).min(4095);
        let mapped = self.0[i] + (self.0[i + 1] - self.0[i]) * (x - i as f32);
        // Lift near-black neutrals without amplifying sensor chroma noise.
        let k = (mapped / y.max(1e-7)).min(4.);
        p.map(|v| mapped + (v - y) * k)
    }
}
