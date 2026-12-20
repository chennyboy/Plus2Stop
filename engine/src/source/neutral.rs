use super::{Cache, Geometry, Recipe, Response};
use anyhow::{Result, ensure};
use serde_json::json;
use std::path::Path;

impl Cache {
    /// Estimate scene balance on a small native patch, before creative edits,
    /// regardless of the preview scale or the state of any display curves.
    pub fn neutral(&mut self, path: &Path, recipe: &Recipe, [u, v]: [f32; 2]) -> Result<Response> {
        self.load(path)?;
        let src = &self.input.as_ref().unwrap().1;
        let mut geo = Geometry::new(src, 0, recipe);
        let (w, h) = (geo.w, geo.h);
        let x = ((u.clamp(0., 1.) * w as f32) as u32).min(w - 1);
        let y = ((v.clamp(0., 1.) * h as f32) as u32).min(h - 1);
        let (left, top) = (x.saturating_sub(5), y.saturating_sub(5));
        geo.x += left;
        geo.y += top;
        geo.w = w.min(x + 6) - left;
        geo.width = geo.w;
        geo.h = h.min(y + 6) - top;
        geo.height = geo.h;
        let tile = geo.sample(src);
        let mut sum = [0.; 3];
        let mut count = 0;
        for (index, pixel) in tile.pixels.iter().enumerate() {
            if tile.alpha.as_ref().is_some_and(|a| a[index] < 0.99)
                || pixel.iter().any(|x| !(0.003..0.985).contains(x))
            {
                continue;
            }
            for i in 0..3 {
                sum[i] += pixel[i];
            }
            count += 1;
        }
        ensure!(
            count > 0 && count * 2 >= tile.pixels.len(),
            "Choose a midtone gray, away from clipping or transparency"
        );
        let [r, g, b] = sum.map(|v: f32| v.log2());
        let temp = (b - r) / 1.3;
        let tint = (g - (r + b) * 0.5) / 0.65;
        let setting = |v: f32| (100. * v.clamp(-1., 1.)).round() as i32;
        Ok((
            json!({"temperature":setting(temp),"tint":setting(tint),"limited":temp.abs()>1.||tint.abs()>1.,"count":count}),
            vec![],
        ))
    }
}
