use crate::metrics::Host;
use ratatui::{
    Frame,
    layout::Rect,
    style::{Color, Style},
    widgets::{Clear, Paragraph},
};

const INK: Color = Color::Rgb(144, 217, 191);
const BACK: Color = Color::Rgb(10, 23, 24);

fn line(frame: &mut Frame, area: Rect, row: u16, text: &str, color: Color) {
    if row < area.height {
        frame.render_widget(
            Paragraph::new(text).style(Style::default().fg(color).bg(BACK)),
            Rect::new(area.x, area.y + row, area.width, 1),
        );
    }
}

pub fn cores(frame: &mut Frame, area: Rect, host: &Host) {
    frame.render_widget(Clear, area);
    let r = crate::holo::hud::plate(
        frame,
        area,
        "02 CPU / EVERY CORE",
        "HOST",
        INK,
        false,
        false,
    );
    let Some(sample) = host.latest() else {
        line(frame, r, 0, "CPU SAMPLE UNAVAILABLE", INK);
        return;
    };
    let n = sample.cores.len();
    line(frame, r, 0, &host.identity.processor, INK);
    if let Some(cpu) = sample.cpu {
        line(
            frame,
            r,
            1,
            &format!("TOTAL {:5.1}%   KERNEL {:5.1}%", cpu.busy, cpu.kernel),
            INK,
        );
    }
    line(frame, r, 2, &format!("LOGICAL CORES: {n} / LIVE LOAD"), INK);
    let columns = if r.width >= 42 { 2 } else { 1 };
    let rows = n
        .div_ceil(columns)
        .min(r.height.saturating_sub(7).max(1) as usize)
        .max(1);
    let per_page = rows * columns;
    let offset = if n > per_page {
        (crate::model::now() as usize / 5 % n.div_ceil(per_page)) * per_page
    } else {
        0
    };
    for (i, core) in sample.cores.iter().skip(offset).take(per_page).enumerate() {
        let column = i / rows;
        let row = i % rows;
        let width = r.width / columns as u16;
        let cell = Rect::new(r.x + column as u16 * width, r.y + 4 + row as u16, width, 1);
        let text = if let Some(busy) = core.busy {
            let fill = (busy.clamp(0.0, 100.0) / 100.0 * 8.0).round() as usize;
            format!(
                "C{:02} {:5.1}% {}{}",
                core.id,
                busy,
                "▰".repeat(fill),
                "·".repeat(8 - fill)
            )
        } else {
            format!("C{:02}   --   awaiting delta", core.id)
        };
        let color = if core.busy.is_some_and(|v| v > 80.0) {
            Color::Rgb(255, 193, 95)
        } else {
            INK
        };
        frame.render_widget(
            Paragraph::new(text).style(Style::default().fg(color).bg(BACK)),
            cell,
        );
    }
    if let Some([a, b, c]) = host.load {
        line(
            frame,
            r,
            r.height.saturating_sub(3),
            &format!("LOAD 1/5/15m  {a:.2} / {b:.2} / {c:.2}"),
            INK,
        );
    }
    if let Some(count) = host.processes {
        line(
            frame,
            r,
            r.height.saturating_sub(2),
            &format!("HOST PROCESSES {count}"),
            INK,
        );
    }
    if n > per_page {
        line(
            frame,
            r,
            r.height.saturating_sub(1),
            "Core groups rotate every 5 seconds",
            INK,
        );
    }
}

pub fn memory_summary(frame: &mut Frame, area: Rect, host: &Host) {
    let start = (area.y..area.bottom()).find(|&y| {
        let text: String = (area.x..area.right())
            .map(|x| frame.buffer_mut()[(x, y)].symbol().to_string())
            .collect();
        text.contains("TOP MEMORY CONSUMERS")
    });
    let Some(y) = start else {
        return;
    };
    let r = Rect::new(
        area.x + 2,
        y,
        area.width.saturating_sub(4),
        area.bottom().saturating_sub(y + 1),
    );
    frame.render_widget(Clear, r);
    crate::theme::fill(frame.buffer_mut(), r, BACK);
    let gib = |v: Option<u64>| {
        v.map_or_else(
            || "--".into(),
            |v| format!("{:.1} GiB", v as f64 / 1073741824.0),
        )
    };
    line(frame, r, 0, "MEMORY / SWAP", INK);
    line(
        frame,
        r,
        1,
        &format!(
            "TOTAL {}  USED {}",
            gib(host.memory.total),
            gib(host.memory.used())
        ),
        INK,
    );
    line(
        frame,
        r,
        2,
        &format!("AVAILABLE {}", gib(host.memory.available)),
        INK,
    );
    line(
        frame,
        r,
        3,
        &format!(
            "SWAP USED {} / {}",
            gib(host.memory.swap_used()),
            gib(host.memory.swap_total)
        ),
        INK,
    );
}
