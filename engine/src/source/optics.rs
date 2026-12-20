//! Inverse lens and perspective map in oriented, uncropped coordinates.
//! Every output, including a 1:1 tile, shares the same optical center.
use super::{Frame, Geometry, Recipe};

#[derive(Clone, Copy, PartialEq)]
pub(super) struct Lens {
    x: f32,
    y: f32,
    sin: f32,
    cos: f32,
    scale: f32,
    radial: f32,
    vertical: f32,
    horizontal: f32,
}
impl Lens {
    pub(super) fn new(w: u32, h: u32, r: &Recipe) -> Option<Self> {
        if [r.angle, r.distortion, r.vertical, r.horizontal, r.zoom]
            .iter()
            .all(|v| *v == 0.)
        {
            return None;
        }
        let (sin, cos) = r.angle.clamp(-45., 45.).to_radians().sin_cos();
        let x = w as f32 * 0.5;
        let y = h as f32 * 0.5;
        let radial = r.distortion.clamp(-100., 100.) * 0.002;
        let vertical = r.vertical.clamp(-100., 100.) * 0.002;
        let horizontal = r.horizontal.clamp(-100., 100.) * 0.002;
        // Bound both denominators and rotated extents over the entire frame.
        let rotation = cos + sin.abs() * x.max(y) / x.min(y);
        let scale = (1. - vertical.abs() - horizontal.abs())
            / ((1. + radial.max(0.)) * rotation * (1. + r.zoom.clamp(0., 100.) * 0.01));
        Some(Self {
            x,
            y,
            sin,
            cos,
            scale,
            radial,
            vertical,
            horizontal,
        })
    }
    fn project(self, x: f32, y: f32) -> [f32; 2] {
        let (u, v) = (x - self.x, y - self.y);
        let (a, b) = (u / self.x, v / self.y);
        let k = self.scale
            * (1. + self.radial * (u * u + v * v) / (self.x * self.x + self.y * self.y))
            / (1. + self.vertical * b + self.horizontal * a);
        [
            self.x - 0.5 + k * (self.cos * u + self.sin * v),
            self.y - 0.5 + k * (self.cos * v - self.sin * u),
        ]
    }
    pub(super) fn pixel(self, geo: Geometry, src: &Frame, x: u32, y: u32) -> ([f32; 3], f32) {
        let (w, h) = ((2. * self.x) as i32, (2. * self.y) as i32);
        let (dx, dy) = (
            geo.w as f32 / geo.width as f32,
            geo.h as f32 / geo.height as f32,
        );
        let samples = (dx.max(dy) * self.scale).round().clamp(1., 4.) as i32;
        let mut color = [0.; 3];
        let mut alpha = 0.;
        let uncut = Geometry { x: 0, y: 0, ..geo };
        for iy in 0..samples {
            for ix in 0..samples {
                let [sx, sy] = self.project(
                    geo.x as f32 + dx * (x as f32 + (ix as f32 + 0.5) / samples as f32),
                    geo.y as f32 + dy * (y as f32 + (iy as f32 + 0.5) / samples as f32),
                );
                let (bx, by) = (sx.floor() as i32, sy.floor() as i32);
                let (fx, fy) = (sx - bx as f32, sy - by as f32);
                let mut mix = |i: i32, j: i32, weight: f32| {
                    let pos = uncut.index(
                        src,
                        (bx + i).clamp(0, w - 1) as u32,
                        (by + j).clamp(0, h - 1) as u32,
                    );
                    let a = weight * src.alpha.as_ref().map_or(1., |v| v[pos]);
                    alpha += a;
                    for (c, value) in color.iter_mut().zip(src.pixels[pos]) {
                        *c += value * a;
                    }
                };
                if samples == 1 && src.alpha.is_none() {
                    let xs = cubic(fx);
                    for (j, wy) in cubic(fy).into_iter().enumerate() {
                        for (i, wx) in xs.into_iter().enumerate() {
                            mix(i as i32 - 1, j as i32 - 1, wx * wy);
                        }
                    }
                } else {
                    mix(0, 0, (1. - fx) * (1. - fy));
                    mix(1, 0, fx * (1. - fy));
                    mix(0, 1, (1. - fx) * fy);
                    mix(1, 1, fx * fy);
                }
            }
        }
        (
            color.map(|v| v / alpha.max(1e-12)),
            (alpha / (samples * samples) as f32).clamp(0., 1.),
        )
    }
}
#[test]
fn fills_extreme_frames_and_preserves_optical_center() {
    for (w, h) in [(1, 500), (800, 600), (600, 800)] {
        for sign in [-1., 1.] {
            let params = serde_json::json!({"angle":sign*45.,"vertical":-100.,"horizontal":100.,"distortion":sign*100.});
            let lens = Lens::new(w, h, &serde_json::from_value(params).unwrap()).unwrap();
            assert_eq!(lens.project(lens.x, lens.y), [lens.x - 0.5, lens.y - 0.5]);
            for i in 0..=20 {
                for j in 0..=20 {
                    let [x, y] = lens.project(w as f32 * i as f32 / 20., h as f32 * j as f32 / 20.);
                    assert!(
                        (-0.501..=w as f32 - 0.499).contains(&x)
                            && (-0.501..=h as f32 - 0.499).contains(&y)
                    );
                }
            }
        }
    }
}
fn cubic(t: f32) -> [f32; 4] {
    let u = 1. - t;
    [
        -0.5 * t * u * u,
        1. - 2.5 * t * t + 1.5 * t * t * t,
        1. - 2.5 * u * u + 1.5 * u * u * u,
        -0.5 * u * t * t,
    ]
}
