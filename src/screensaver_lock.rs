//! The locked presentation retains the full wall. Native compositing softens
//! the center underneath macOS controls; only terminal hints are removed here.
use ratatui::{Frame, layout::Rect};

pub fn remove_terminal_hints(frame: &mut Frame, rect: Rect) {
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
