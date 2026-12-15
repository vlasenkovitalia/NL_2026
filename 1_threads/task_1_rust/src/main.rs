use std::env;
use std::fs::{self, File};
use std::io::{self, BufWriter, Write};
use std::path::Path;
use std::str::{FromStr, SplitWhitespace};
use std::thread;
use std::time::Instant;

type Point = (u32, u32);

struct Input {
    width: u32,
    height: u32,
    centers: Vec<Point>,
}

fn squared_distance(x: u32, y: u32, center: Point) -> i128 {
    let dx = i128::from(x) - i128::from(center.0);
    let dy = i128::from(y) - i128::from(center.1);
    dx * dx + dy * dy
}

fn nearest_center(x: u32, y: u32, centers: &[Point]) -> usize {
    let mut best_index = 0;
    let mut best_distance = squared_distance(x, y, centers[0]);

    for (index, &center) in centers.iter().enumerate().skip(1) {
        let distance = squared_distance(x, y, center);
        if distance < best_distance {
            best_distance = distance;
            best_index = index;
        }
    }

    best_index
}

// The original sequential implementation is kept as a reference for tests.
#[cfg(test)]
fn voronoi_sequential(width: u32, height: u32, centers: &[Point]) -> Vec<usize> {
    let mut result = Vec::new();
    for y in 0..height {
        for x in 0..width {
            result.push(nearest_center(x, y, centers));
        }
    }
    result
}

fn worker_count(height: u32, requested: usize) -> usize {
    requested.min(height as usize)
}

fn voronoi_parallel(
    width: u32,
    height: u32,
    centers: &[Point],
    requested_threads: usize,
) -> Result<Vec<usize>, Box<dyn std::error::Error>> {
    if width == 0 || height == 0 || centers.is_empty() || requested_threads == 0 {
        return Err("Field dimensions, center count and thread count must be positive".into());
    }

    let width = width as usize;
    let height = height as usize;
    let threads = worker_count(height as u32, requested_threads);
    let pixel_count = width.checked_mul(height).ok_or("Image is too large")?;
    let mut result = Vec::new();
    result.try_reserve_exact(pixel_count)?;
    result.resize(pixel_count, 0usize);

    let base_rows = height / threads;
    let extra_rows = height % threads;

    // Each worker owns a separate mutable slice of the same output vector.
    thread::scope(|scope| -> io::Result<()> {
        let mut remaining = result.as_mut_slice();
        let mut start_y = 0usize;

        for index in 0..threads {
            let rows = base_rows + if index < extra_rows { 1 } else { 0 };
            let (part, rest) = remaining.split_at_mut(rows * width);
            remaining = rest;
            let first_y = start_y;
            start_y += rows;

            thread::Builder::new().spawn_scoped(scope, move || {
                for (local_y, row) in part.chunks_mut(width).enumerate() {
                    let y = (first_y + local_y) as u32;
                    for (x, pixel) in row.iter_mut().enumerate() {
                        *pixel = nearest_center(x as u32, y, centers);
                    }
                }
            })?;
        }
        Ok(())
    })?;

    // All workers have finished; their slices form the complete raster.
    Ok(result)
}

fn parse_next<T: FromStr>(tokens: &mut SplitWhitespace<'_>, name: &str) -> Result<T, String> {
    tokens
        .next()
        .ok_or_else(|| format!("Missing {name}"))?
        .parse::<T>()
        .map_err(|_| format!("Invalid {name}"))
}

fn parse_input(text: &str) -> Result<Input, String> {
    let mut tokens = text.split_whitespace();
    let width: u32 = parse_next(&mut tokens, "width")?;
    let height: u32 = parse_next(&mut tokens, "height")?;
    let count: usize = parse_next(&mut tokens, "center count")?;

    if width == 0 || height == 0 || count == 0 {
        return Err("Field dimensions and center count must be positive".into());
    }

    let mut centers = Vec::new();
    for index in 0..count {
        let x: u32 = parse_next(&mut tokens, "center x")?;
        let y: u32 = parse_next(&mut tokens, "center y")?;
        if x >= width || y >= height {
            return Err(format!("Center {index} is outside the field"));
        }
        centers.push((x, y));
    }

    if tokens.next().is_some() {
        return Err("Unexpected extra input data".into());
    }

    Ok(Input {
        width,
        height,
        centers,
    })
}

// A deterministic RGB color for each center index.
fn center_color(index: usize) -> [u8; 3] {
    match index {
        0 => [0, 191, 255], // blue
        1 => [255, 0, 0],   // red
        _ => {
            let color = (index as u32).wrapping_mul(0x9E3779).wrapping_add(0x397AC4);
            [(color >> 16) as u8, (color >> 8) as u8, color as u8]
        }
    }
}

fn write_ppm<W: Write>(writer: &mut W, width: u32, height: u32, image: &[usize]) -> io::Result<()> {
    write!(writer, "P6\n{width} {height}\n255\n")?;
    for &index in image {
        writer.write_all(&center_color(index))?;
    }
    Ok(())
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<String> = env::args().collect();
    if args.len() != 4 {
        return Err("Usage: task_1_rust <input.txt> <threads> <output.ppm>".into());
    }

    let threads: usize = args[2].parse().map_err(|_| "Invalid thread count")?;
    if threads == 0 {
        return Err("Thread count must be positive".into());
    }

    let input = parse_input(&fs::read_to_string(&args[1])?)?;
    let actual_threads = worker_count(input.height, threads);

    let start = Instant::now();
    let image = voronoi_parallel(input.width, input.height, &input.centers, threads)?;
    let elapsed = start.elapsed();

    let output_path = Path::new(&args[3]);
    if let Some(parent) = output_path.parent()
        && !parent.as_os_str().is_empty()
    {
        fs::create_dir_all(parent)?;
    }

    let mut writer = BufWriter::new(File::create(output_path)?);
    write_ppm(&mut writer, input.width, input.height, &image)?;
    writer.flush()?;

    println!("Field: {} x {}", input.width, input.height);
    println!("Centers: {}", input.centers.len());
    println!("Threads requested: {threads}");
    println!("Threads used: {actual_threads}");
    println!("Computation time: {:.3} ms", elapsed.as_secs_f64() * 1000.0);
    println!("Output: {}", output_path.display());
    Ok(())
}

fn main() {
    if let Err(error) = run() {
        eprintln!("Error: {error}");
        std::process::exit(1);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn one_center() {
        let centers = [(2, 1)];
        for threads in [1, 3, 10] {
            let image = voronoi_parallel(5, 4, &centers, threads).unwrap();
            assert_eq!(image, vec![0; 20]);
        }
    }

    #[test]
    fn two_centers_vertical_boundary() {
        let centers = [(2, 3), (8, 3)];
        let expected = [0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1].repeat(7);
        for threads in [1, 2, 4, 7, 10] {
            let image = voronoi_parallel(11, 7, &centers, threads).unwrap();
            assert_eq!(image, expected);
        }
    }

    #[test]
    fn two_centers_horizontal_boundary() {
        let centers = [(1, 1), (1, 5)];
        let mut expected = vec![0; 3 * 4];
        expected.extend(vec![1; 3 * 3]);
        let image = voronoi_parallel(3, 7, &centers, 3).unwrap();
        assert_eq!(image, expected);
    }

    #[test]
    fn equal_distances_choose_smaller_index() {
        let centers = [(8, 3), (2, 3), (8, 3)];
        assert_eq!(nearest_center(5, 3, &centers), 0);
        assert_eq!(nearest_center(8, 3, &centers), 0);
        assert_eq!(nearest_center(2, 3, &centers), 1);
    }

    #[test]
    fn parallel_matches_sequential() {
        let centers = [(0, 0), (12, 4), (5, 8), (9, 2)];
        let expected = voronoi_sequential(13, 9, &centers);
        let single = voronoi_parallel(13, 9, &centers, 1).unwrap();
        assert_eq!(single, expected);
        for threads in [2, 3, 4, 8, 9, 16] {
            let image = voronoi_parallel(13, 9, &centers, threads).unwrap();
            assert_eq!(image, single);
        }
    }

    #[test]
    fn ppm_format() {
        let mut actual = Vec::new();
        write_ppm(&mut actual, 2, 1, &[0, 1]).unwrap();
        let mut expected = b"P6\n2 1\n255\n".to_vec();
        expected.extend_from_slice(&[0, 191, 255, 255, 0, 0]);
        assert_eq!(actual, expected);
    }

    #[test]
    fn input_validation() {
        let input = parse_input("11 7\n2\n2 3\n8 3\n").unwrap();
        assert_eq!((input.width, input.height), (11, 7));
        assert_eq!(input.centers, vec![(2, 3), (8, 3)]);
        for invalid in [
            "0 7 1 0 0",
            "11 0 1 0 0",
            "11 7 0",
            "11 7 2 2 3",
            "11 7 1 11 0",
            "11 7 1 0 7",
            "11 7 1 -1 0",
            "11 7 1 2 3 extra",
        ] {
            assert!(parse_input(invalid).is_err(), "Accepted: {invalid}");
        }
        assert!(voronoi_parallel(11, 7, &[(2, 3)], 0).is_err());
    }
}
