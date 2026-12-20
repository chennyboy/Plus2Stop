use super::{Frame, Pixel, gains, luma, norm, smooth, unit};
use rayon::prelude::*;
use serde::Deserialize;
use std::borrow::Cow;

#[derive(Clone, Default, Deserialize, PartialEq)]
#[serde(rename_all = "lowercase")]
enum Kind {
    #[default]
    Radial,
    Linear,
    Brush,
}
#[derive(Clone, Default, Deserialize, PartialEq)]
#[serde(default)]
pub(super) struct Mask {
    #[serde(rename = "type")]
    kind: Kind,
    x: f32,
    y: f32,
    x2: f32,
    y2: f32,
    radius: f32,
    feather: f32,
    invert: bool,
    exposure: f32,
    temperature: f32,
    saturation: f32,
    pub points: Vec<[f32; 2]>,
    breaks: Vec<usize>,
}

struct Segment {
    x: f32,
    y: f32,
    dx: f32,
    dy: f32,
    inv: f32,
}
impl Segment {
    fn new([x, y]: [f32; 2], [x2, y2]: [f32; 2]) -> Self {
        let (dx, dy) = (x2 - x, y2 - y);
        let inv = 1. / (dx * dx + dy * dy).max(1e-10);
        Self { x, y, dx, dy, inv }
    }
    fn project(&self, x: f32, y: f32) -> f32 {
        unit(((x - self.x) * self.dx + (y - self.y) * self.dy) * self.inv)
    }
    fn distance2(&self, x: f32, y: f32) -> f32 {
        let t = self.project(x, y);
        let (dx, dy) = (x - self.x - t * self.dx, y - self.y - t * self.dy);
        dx * dx + dy * dy
    }
    // Clip the stroke against a radius-expanded scanline. Evaluate only
    // pixels its round-ended segment could cover, even on long diagonals.
    fn bounds(&self, y: f32, r: f32, w: usize) -> std::ops::Range<usize> {
        let low = self.y.min(self.y + self.dy);
        let high = self.y.max(self.y + self.dy);
        if y < low - r || y > high + r {
            return 0..0;
        }
        let (x0, x1) = if self.dy.abs() < 1e-6 {
            (self.x, self.x + self.dx)
        } else {
            let at = |y: f32| self.x + self.dx * unit((y - self.y) / self.dy);
            (at(y - r), at(y + r))
        };
        (x0.min(x1) - r) as usize..((x0.max(x1) + r).ceil() as usize).min(w)
    }
}
impl Mask {
    pub fn paint(&self, frame: &mut Cow<Frame>) {
        let sat = norm(self.saturation);
        let wb = gains(self.exposure.clamp(-5., 5.), norm(self.temperature), 0.);
        if sat == 0. && wb == [1.; 3] {
            return;
        }
        let w = frame.width as usize;
        let [ox, oy, fw, fh] = frame.area;
        let point = |[x, y]: [f32; 2]| {
            [
                unit(x) * fw as f32 - ox as f32,
                unit(y) * fh as f32 - oy as f32,
            ]
        };
        let start = point([self.x, self.y]);
        let line = Segment::new(start, point([self.x2, self.y2]));
        let radius = unit(self.radius) * fw.min(fh) as f32;
        let feather = unit(self.feather);
        let mut stroke = vec![];
        if matches!(self.kind, Kind::Brush) {
            if self.points.is_empty() {
                return;
            }
            let mut prev = point(self.points[0]);
            // Separate pointer gestures share coverage, not a connecting line.
            for (i, &pt) in self.points.iter().enumerate() {
                let next = point(pt);
                if self.breaks.binary_search(&i).is_ok() {
                    prev = next;
                }
                stroke.push(Segment::new(prev, next));
                prev = next;
            }
        } else if !matches!(self.kind, Kind::Linear) {
            stroke.push(Segment::new(start, start));
        }
        let adjust = |p: &mut Pixel, t: f32| {
            let weight = if self.invert { 1. - t } else { t };
            if weight == 0. {
                return;
            }
            let q = std::array::from_fn(|i| p[i] * wb[i]);
            let y = luma(q);
            for i in 0..3 {
                p[i] += (q[i] + (q[i] - y) * sat - p[i]) * weight;
            }
        };
        frame
            .to_mut()
            .pixels
            .par_chunks_mut(w)
            .enumerate()
            .for_each_init(
                || vec![0.; w],
                |coverage, (row, pixels)| {
                    let y = row as f32 + 0.5;
                    if matches!(self.kind, Kind::Linear) {
                        for (x, p) in pixels.iter_mut().enumerate() {
                            let t = line.project(x as f32 + 0.5, y);
                            adjust(p, t + (smooth(t) - t) * feather);
                        }
                        return;
                    }
                    let mut left = w;
                    let mut right = 0;
                    for segment in &stroke {
                        let range = segment.bounds(y, radius, w);
                        if range.is_empty() {
                            continue;
                        }
                        left = left.min(range.start);
                        right = right.max(range.end);
                        for x in range {
                            let d2 = segment.distance2(x as f32 + 0.5, y);
                            if d2 < radius * radius {
                                let opacity = if feather == 0. {
                                    1.
                                } else {
                                    smooth((radius - d2.sqrt()) / (radius * feather))
                                };
                                coverage[x] = opacity.max(coverage[x]);
                            }
                        }
                    }
                    if self.invert {
                        left = 0;
                        right = w;
                    }
                    for x in left..right {
                        adjust(&mut pixels[x], coverage[x]);
                        coverage[x] = 0.;
                    }
                },
            );
    }
}
