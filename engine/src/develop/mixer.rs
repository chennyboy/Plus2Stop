use super::{Pixel, Recipe, luma, norm, smooth};

// Translate color filters into density before collapsing to a neutral print.
pub(super) fn monochrome([r, g, b]: Pixel, [wr, wg, wb]: Pixel) -> Pixel {
    [((r * wr + g * wg + b * wb) / 100.).max(0.); 3]
}

// Hue is measured in a perceptual (square-root) domain. The non-uniform
// anchors keep the orange skin-tone band separate from red and yellow.
const SECTORS: [f32; 9] = [0., 30., 60., 120., 180., 240., 275., 320., 360.];
pub(super) struct Mixer([[f32; 3]; 8]);
impl Mixer {
    pub fn new(r: &Recipe) -> Option<Self> {
        let mut values = [[0.; 3]; 8];
        for (i, v) in values.iter_mut().enumerate() {
            *v = [norm(r.hue[i]) * 0.5, norm(r.sat[i]), norm(r.lum[i])];
        }
        (values != [[0.; 3]; 8]).then_some(Self(values))
    }
    fn weights(&self, hue: f32) -> [f32; 3] {
        let next = SECTORS.partition_point(|&x| x < hue).clamp(1, 8);
        let t = smooth((hue - SECTORS[next - 1]) / (SECTORS[next] - SECTORS[next - 1]));
        std::array::from_fn(|i| self.0[next - 1][i] * (1. - t) + self.0[next % 8][i] * t)
    }
    pub fn apply(&self, p: Pixel) -> Pixel {
        let [r, g, b] = p.map(|v| v.max(0.).sqrt());
        let top = r.max(g).max(b);
        let low = r.min(g).min(b);
        let span = top - low;
        if span < 1e-6 {
            return p;
        }
        let hue = if top == r {
            (g - b) / span + if g < b { 6. } else { 0. }
        } else if top == g {
            (b - r) / span + 2.
        } else {
            (r - g) / span + 4.
        };
        let [shift, sat, lum] = self.weights(hue * 60.);
        if [shift, sat, lum] == [0.; 3] {
            return p;
        }
        let hue = hue + shift;
        let hue = if hue < 0. {
            hue + 6.
        } else if hue >= 6. {
            hue - 6.
        } else {
            hue
        };
        let f = hue - hue.floor();
        let up = low + span * f;
        let down = top - span * f;
        let rgb = match hue as u32 {
            0 => [top, up, low],
            1 => [down, top, low],
            2 => [low, top, up],
            3 => [low, down, top],
            4 => [up, low, top],
            _ => [top, low, down],
        }
        .map(|v| v * v);
        // Protect neutral areas from a jump as the dominant hue changes.
        let y = luma(rgb);
        let gain = (lum * smooth(4. * span / top)).exp2() * luma(p) / y.max(1e-10);
        rgb.map(|v| (v + (v - y) * sat) * gain)
    }
}
