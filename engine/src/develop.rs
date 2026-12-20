//! Scene-referred processing. The input and geometry preview are immutable;
//! neither this pass nor any export changes what the next edit starts from.
mod detail;
mod mask;
mod mixer;
#[cfg(test)]
mod tests;
mod tone;

use crate::source::Frame;
use anyhow::{Result, ensure};
use rayon::prelude::*;
use serde::Deserialize;
use std::borrow::Cow;

#[derive(Deserialize)]
struct Look {
    version: u32,
    amount: f32,
    settings: Box<Recipe>,
}

#[derive(Default, Deserialize)]
#[serde(default)]
pub struct Recipe {
    pub turns: i32,
    pub flip: i32,
    pub crop: Option<[f32; 4]>,
    pub angle: f32,
    pub distortion: f32,
    pub vertical: f32,
    pub horizontal: f32,
    pub zoom: f32,
    exposure: f32,
    contrast: f32,
    highlights: f32,
    shadows: f32,
    whites: f32,
    blacks: f32,
    temperature: f32,
    tint: f32,
    vibrance: f32,
    saturation: f32,
    clarity: f32,
    sharpen: f32,
    denoise: f32,
    chroma: f32,
    rolloff: f32,
    red: Vec<[f32; 2]>,
    green: Vec<[f32; 2]>,
    blue: Vec<[f32; 2]>,
    vignette: f32,
    grain: f32,
    curve: Vec<[f32; 2]>,
    hue: [f32; 8],
    sat: [f32; 8],
    lum: [f32; 8],
    look: Option<Look>,
    mono: Option<Pixel>,
    masks: Vec<mask::Mask>,
}
fn clarity_radius(w: u32, h: u32) -> u32 {
    (w.min(h) / 75).clamp(2, 128)
}
impl Recipe {
    pub fn has_look(&self) -> bool {
        self.look.as_ref().is_some_and(|layer| layer.amount > 0.)
    }
    pub fn padding(&self, w: u32, h: u32) -> u32 {
        let extra = self
            .look
            .as_ref()
            .filter(|l| l.amount > 0.)
            .map_or(0, |l| l.settings.padding(w, h));
        extra
            + if self.clarity != 0. {
                2 * clarity_radius(w, h)
            } else {
                1
            }
    }
    pub fn validate(&self) -> Result<()> {
        if let Some(layer) = &self.look {
            let s = &layer.settings;
            ensure!(
                layer.version == 1
                    && layer.amount.is_finite()
                    && s.look.is_none()
                    && s.masks.is_empty()
                    && s.crop.is_none(),
                "Invalid creative layer"
            );
            if let Some(weights) = s.mono {
                ensure!(
                    weights.iter().all(|w| (0.0..=100.).contains(w))
                        && (weights.iter().sum::<f32>() - 100.).abs() < 0.001,
                    "Invalid monochrome mix"
                );
            }
            s.validate()?;
        }
        ensure!(
            [&self.curve, &self.red, &self.green, &self.blue]
                .iter()
                .all(|c| c.len() <= 1024),
            "Tone curve exceeds 1024 points"
        );
        ensure!(
            self.masks.len() <= 256
                && self.masks.iter().map(|m| m.points.len()).sum::<usize>() <= 32768,
            "Recipe exceeds 256 masks or 32768 control points"
        );
        Ok(())
    }
}
type Pixel = [f32; 3];
fn norm(x: f32) -> f32 {
    x.clamp(-100., 100.) * 0.01
}
fn unit(x: f32) -> f32 {
    x.clamp(0., 1.)
}
fn smooth(t: f32) -> f32 {
    let t = unit(t);
    t * t * (3. - 2. * t)
}
fn luma([r, g, b]: Pixel) -> f32 {
    0.2126 * r + 0.7152 * g + 0.0722 * b
}
fn gains(ev: f32, temp: f32, tint: f32) -> Pixel {
    [
        ev + temp * 0.65 + tint * 0.25,
        ev - tint * 0.4,
        ev - temp * 0.65 + tint * 0.25,
    ]
    .map(f32::exp2)
}
fn noise(i: u32) -> f32 {
    // Deterministic triangular grain, independent of worker count and scheduling.
    let mut x = i.wrapping_mul(747796405).wrapping_add(2891336453);
    x = ((x >> ((x >> 28) + 4)) ^ x).wrapping_mul(277803737);
    x ^= x >> 22;
    ((x & 65535) + (x >> 16)) as f32 / 65535. - 1.
}

#[derive(PartialEq)]
pub struct LocalKey {
    color: Option<([[f32; 8]; 3], [f32; 2])>,
    detail: [f32; 4],
    masks: Vec<mask::Mask>,
}
impl LocalKey {
    fn color(r: &Recipe) -> Option<([[f32; 8]; 3], [f32; 2])> {
        let bands = [r.hue, r.sat, r.lum];
        (bands != [[0.; 8]; 3]).then_some((bands, [r.temperature, r.tint]))
    }
    pub fn new(r: &Recipe) -> Self {
        Self {
            color: Self::color(r),
            detail: [r.clarity, r.sharpen, r.denoise, r.chroma],
            masks: r.masks.clone(),
        }
    }
    pub fn matches(&self, r: &Recipe) -> bool {
        self.detail == [r.clarity, r.sharpen, r.denoise, r.chroma]
            && self.masks == r.masks
            && self.color == Self::color(r)
    }
}

pub fn prepare<'a>(src: &'a Frame, r: &Recipe) -> Cow<'a, Frame> {
    let mut frame = detail::prepare(src, r);
    for m in &r.masks {
        m.paint(&mut frame);
    }
    // The color mixer is homogeneous in exposure, so it can be cached
    // before EV but must include temperature/tint in its key.
    if let Some(mixer) = mixer::Mixer::new(r) {
        let wb = gains(0., norm(r.temperature), norm(r.tint));
        frame
            .to_mut()
            .pixels
            .par_iter_mut()
            .for_each(|p| *p = mixer.apply(std::array::from_fn(|i| p[i] * wb[i])));
    }
    frame
}

// Evaluate the global pass at the output boundary. No intermediate full-size
// RGB float copy or parallel collection/concatenation on every slider tick.
pub struct Render<'a> {
    pub src: Cow<'a, Frame>,
    global: Option<Global>,
    print: Option<Print>,
}
struct Print {
    amount: f32,
    pass: Global,
    detail: Option<Frame>,
}
struct Global {
    mix: Option<mixer::Mixer>,
    mono: Option<Pixel>,
    tone: Option<tone::Tone>,
    channels: Option<tone::Channels>,
    rolloff: f32,
    sat: f32,
    vib: f32,
    grain: f32,
    vignette: f32,
    wb: Pixel,
    sx: f32,
    sy: f32,
}
impl<'a> Render<'a> {
    pub fn new(src: Cow<'a, Frame>, r: &Recipe) -> Self {
        let global = Global::new(&src, r, false);
        let print = r.look.as_ref().filter(|l| l.amount > 0.).map(|l| {
            // Only spatial styles need another frame. Work on the already
            // corrected pixels, never the cached source or another look.
            let detail = match detail::prepare(&src, &l.settings) {
                Cow::Borrowed(_) => None,
                Cow::Owned(frame) => Some(frame),
            };
            Print {
                amount: unit(l.amount / 100.),
                pass: Global::new(&src, &l.settings, true).unwrap(),
                detail,
            }
        });
        Self { src, global, print }
    }
    #[inline]
    pub fn pixel(&self, index: usize, p: Pixel) -> Pixel {
        let base = |p| {
            self.global
                .as_ref()
                .map_or(p, |g| g.apply(&self.src, index, p, self.src.sensor))
        };
        let Some(print) = &self.print else {
            return base(p);
        };
        let input = print.detail.as_ref().map_or(p, |frame| frame.pixels[index]);
        let target = print.pass.apply(&self.src, index, base(input), false);
        if print.amount == 1. {
            return target;
        }
        tone::blend(base(p), target, print.amount)
    }
}
impl Global {
    fn new(src: &Frame, r: &Recipe, creative: bool) -> Option<Self> {
        let tone = tone::Tone::new(r);
        let (sat, vib, grain, vignette) = (
            norm(r.saturation),
            norm(r.vibrance),
            norm(r.grain).max(0.),
            norm(r.vignette),
        );
        // One stop of headroom in the camera base profile, with a soft output
        // shoulder *after* exposure, so lowering EV can still retrieve highlights.
        let ev = r.exposure.clamp(-5., 5.) + if src.sensor && !creative { 1. } else { 0. };
        let wb = if !creative && LocalKey::color(r).is_some() {
            [ev.exp2(); 3]
        } else {
            gains(ev, norm(r.temperature), norm(r.tint))
        };
        let channels = tone::Channels::new(r);
        let global = creative
            || src.sensor
            || channels.is_some()
            || tone.is_some()
            || wb != [1.; 3]
            || [sat, vib, grain, vignette].iter().any(|&x| x != 0.);
        let sx = 2. / src.area[2] as f32;
        let sy = 2. / src.area[3] as f32;
        global.then_some(Global {
            mix: if creative { mixer::Mixer::new(r) } else { None },
            mono: if creative { r.mono } else { None },
            channels,
            rolloff: norm(r.rolloff).max(0.),
            tone,
            sat,
            vib,
            grain,
            vignette,
            wb,
            sx,
            sy,
        })
    }
    #[inline]
    fn apply(&self, src: &Frame, index: usize, p: Pixel, sensor: bool) -> Pixel {
        let Global {
            ref mix,
            mono,
            ref tone,
            ref channels,
            rolloff,
            sat,
            vib,
            grain,
            vignette,
            wb,
            sx,
            sy,
        } = *self;
        let mut q = std::array::from_fn(|i| p[i] * wb[i]);
        if let Some(mixer) = mix {
            q = mixer.apply(q);
        }
        if let Some(weights) = mono {
            q = mixer::monochrome(q, weights);
        }
        let y = luma(q).max(0.);
        if sat != 0. || vib != 0. {
            let hi = q[0].max(q[1]).max(q[2]);
            let lo = q[0].min(q[1]).min(q[2]);
            let factor = ((1. + sat) * (1. + vib * unit(lo / hi.max(0.00001)))).max(0.);
            q = q.map(|v| y + (v - y) * factor);
        }
        if let Some(tone) = tone {
            q = tone.apply(q, y);
        }
        let [ox, oy, full_width, _] = src.area;
        let index = if grain != 0. || vignette != 0. {
            let stride = src.width as usize;
            (oy as usize + index / stride) * full_width as usize + ox as usize + index % stride
        } else {
            index
        };
        if vignette != 0. {
            let w = full_width as usize;
            let (row, col) = (index / w, index % w);
            let dx = (col as f32 + 0.5) * sx - 1.;
            let dy = (row as f32 + 0.5) * sy - 1.;
            let radius2 = (dx * dx + dy * dy) * 0.5;
            let falloff = (-2.4 * vignette * radius2 * radius2).exp2();
            q = q.map(|v| v * falloff);
        }
        if sensor {
            // Blend toward a common shoulder gain for hue retention. This
            // compresses real headroom, not guessed values for clipped sites.
            let peak = q[0].max(q[1]).max(q[2]);
            let gain = if peak > 0.62 {
                (1. - 0.38 * 0.38 / (peak - 0.24)) / peak
            } else {
                1.
            };
            q = q.map(|v| {
                let compressed = if v <= 0.62 {
                    v
                } else {
                    1. - 0.38 * 0.38 / (v - 0.24)
                };
                compressed + rolloff * (v * gain - compressed)
            });
        }
        if let Some(curves) = channels {
            q = curves.apply(q);
        }
        if grain != 0. {
            let amount = noise(index as u32) * grain * 0.165 * (luma(q).max(0.) + 0.015).sqrt();
            q = q.map(|v| v + amount);
        }
        q
    }
}
