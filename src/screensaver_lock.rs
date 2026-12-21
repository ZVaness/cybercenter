//! A wallpaper composition, not a login view. The center is reserved for macOS.
use super::{agents, host_panels};
use crate::{model::Snapshot, ui::ViewState};
use ratatui::{
    Frame,
    layout::Rect,
    style::{Color, Style},
    widgets::Paragraph,
};
use std::collections::BTreeMap;

pub fn safe_center(width: u16, height: u16) -> Rect {
    let edge = (width / 80).max(1);
    let side = width * 28 / 100;
    Rect::new(
        edge + side,
        0,
        width.saturating_sub(2 * (edge + side)),
        height,
    )
}

pub fn draw(
    frame: &mut Frame,
    state: &ViewState,
    sources: &BTreeMap<String, Snapshot>,
    data: &agents::AgentSnapshot,
    elapsed: f64,
) {
    let area = frame.area();
    crate::holo::begin_frame(
        crate::holo::kitty::runtime_caps(),
        state.ascii,
        state.reduced_color,
        false,
    );
    crate::theme::with_palette(state.palette(), || {
        crate::theme::fill(frame.buffer_mut(), area, Color::Rgb(7, 17, 18));
        let edge = (area.width / 80).max(1);
        let protected = safe_center(area.width, area.height);
        let side = protected.x - edge;
        let top = (area.height / 10).max(3);
        let end = area.height.saturating_sub(3);
        let upper = end.saturating_sub(top + 1) / 2;
        let bottom = top + upper + 1;
        let right = protected.right();
        let panes = [
            (0, Rect::new(edge, top, side, upper)),
            (1, Rect::new(edge, bottom, side, end.saturating_sub(bottom))),
            (2, Rect::new(right, top, side, upper)),
            (
                if (elapsed as u64 / 20).is_multiple_of(2) {
                    3
                } else {
                    4
                },
                Rect::new(right, bottom, side, end.saturating_sub(bottom)),
            ),
        ];
        let host = sources.get("system").and_then(|s| s.host.as_deref());
        for (index, rect) in panes {
            match (index, host) {
                (1, Some(host)) => host_panels::cores(frame, rect, host),
                (2, _) => agents::draw(frame, rect, data),
                _ => {
                    crate::ui::draw_native_pane(frame, rect, state, index, sources);
                    remove_terminal_hint(frame, rect);
                    if let Some(host) = host.filter(|_| index == 3) {
                        host_panels::memory_summary(frame, rect, host);
                    }
                }
            }
        }
        let style = Style::default()
            .fg(Color::Rgb(99, 163, 143))
            .bg(Color::Rgb(7, 17, 18));
        frame.render_widget(
            Paragraph::new("CYBERCENTER\nLOCAL SYSTEM / LIVE").style(style),
            Rect::new(edge, 1, side, 2),
        );
        frame.render_widget(
            Paragraph::new("AI OPERATIONS\nLOCAL PROCESS TELEMETRY").style(style),
            Rect::new(right, 1, side, 2),
        );
    });
}

fn remove_terminal_hint(frame: &mut Frame, rect: Rect) {
    for y in rect.y..rect.bottom() {
        let text: String = (rect.x..rect.right())
            .map(|x| frame.buffer_mut()[(x, y)].symbol().to_string())
            .collect();
        if let Some(position) = text.find("← → View") {
            let start = rect.x + text[..position].chars().count() as u16;
            for x in start..(start + 8).min(rect.right()) {
                frame.buffer_mut()[(x, y)].set_symbol(" ");
            }
        }
    }
}
