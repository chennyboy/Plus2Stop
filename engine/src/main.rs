use anyhow::{Context, Result, bail, ensure};
use serde::Deserialize;
use serde_json::{Value, json};
use std::io::{self, BufRead, Read, Write};
use std::path::PathBuf;

mod develop;
mod sink;
mod source;

#[derive(Deserialize)]
#[serde(rename_all = "lowercase")]
enum Op {
    Thumb,
    Proof,
    Identify,
    Neutral,
    Render,
    Export,
}

#[derive(Deserialize)]
struct Request {
    op: Op,
    path: PathBuf,
    #[serde(default)]
    output: Option<PathBuf>,
    #[serde(default)]
    size: u32,
    quality: Option<i32>,
    #[serde(default)]
    profile: sink::Profile,
    expected: Option<String>,
    #[serde(default)]
    fingerprint: bool,
    point: Option<[f32; 2]>,
    #[serde(default)]
    warnings: bool,
    region: Option<[u32; 4]>,
    #[serde(default)]
    recipe: Option<develop::Recipe>,
}

type Response = (Value, Vec<u8>);
fn process(cache: &mut source::Cache, input: &[u8]) -> Result<Response> {
    let req: Request = serde_json::from_slice(input).context("Invalid request")?;
    ensure!(req.path.is_absolute(), "Source path must be absolute");
    if let Some(r) = &req.recipe {
        r.validate()?;
    }
    // Keep the read guard through decoding and publication, not just hashing.
    let guard = if req.fingerprint || req.expected.is_some() || matches!(req.op, Op::Identify) {
        Some(cache.verify(
            &req.path,
            req.expected.as_deref(),
            matches!(req.op, Op::Render | Op::Neutral | Op::Proof),
        )?)
    } else {
        None
    };
    let (mut meta, bytes) = match req.op {
        Op::Identify => Ok((json!({}), vec![])),
        Op::Neutral => cache.neutral(
            &req.path,
            &req.recipe.unwrap_or_default(),
            req.point.context("Missing sample location")?,
        ),
        Op::Proof => {
            ensure!(
                req.expected.is_some() && (1..=320).contains(&req.size),
                "Invalid proof request"
            );
            cache.proof(&req.path, req.size, &req.recipe.unwrap_or_default())
        }
        Op::Thumb => cache.thumb(
            &req.path,
            req.recipe.as_ref(),
            if req.size == 0 {
                384
            } else {
                req.size.min(4096)
            },
        ),
        op => {
            let output = if matches!(op, Op::Export) {
                let path = req.output.context("Missing output path")?;
                ensure!(path.is_absolute(), "Output path must be absolute");
                Some(sink::Destination::new(
                    path,
                    req.quality.unwrap_or(94).clamp(1, 100) as u8,
                    req.profile,
                )?)
            } else {
                None
            };
            let recipe = req.recipe.unwrap_or_default();
            match output {
                Some(out) => out.export(&cache.render(&req.path, req.size, &recipe)?),
                None => cache.preview(&req.path, req.size, &recipe, req.region, req.warnings),
            }
        }
    }?;
    if let Some((_, digest)) = guard {
        meta["sha256"] = json!(digest);
    }
    Ok((meta, bytes))
}

// Bound a single line, including malformed input. Drain oversized requests so
// the next JSON object is still read from its own line.
fn serve(mut input: impl BufRead, mut output: impl Write) -> io::Result<()> {
    const MAX: u64 = 1024 * 1024;
    let mut cache = source::Cache::default();
    let mut line = Vec::new();
    loop {
        line.clear();
        if input.by_ref().take(MAX + 1).read_until(b'\n', &mut line)? == 0 {
            return Ok(());
        }
        let result = if line.len() as u64 > MAX {
            if !line.ends_with(b"\n") {
                input.skip_until(b'\n')?;
            }
            Err(anyhow::anyhow!("Request exceeds 1 MiB"))
        } else {
            std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| process(&mut cache, &line)))
                .unwrap_or_else(|_| {
                    cache = source::Cache::default();
                    Err(anyhow::anyhow!("Image processing failed"))
                })
        };
        let (header, body) =
            result.unwrap_or_else(|e| (json!({"error":format!("{e:#}")}), Vec::new()));
        writeln!(output, "{header}")?;
        output.write_all(&body)?;
        output.flush()?;
    }
}
fn main() -> Result<()> {
    if let Err(e) = serve(io::stdin().lock(), io::stdout().lock())
        && e.kind() != io::ErrorKind::BrokenPipe
    {
        bail!(e)
    }
    Ok(())
}
