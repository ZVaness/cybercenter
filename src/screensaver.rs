//! In-process macOS adapter. No terminal, network manager, audio capture, saved
//! config/credentials, file widgets, or process list are used. Upstream macOS
//! hardware sampling invokes the system ioreg utility for GPU and disk counters.
use crate::{
    config::{Config, Dashboard, Widget},
    holo::kitty::{self, GpuCaps, GpuMode},
    layout::DeskLayout,
    metrics::Metrics,
    model::{Mode, Snapshot},
    scenes::Kind,
    ui::{Screen, ViewState},
};
use ratatui::{Terminal, backend::TestBackend, style::Modifier};
use std::{collections::BTreeMap, ffi::c_void, sync::Arc};

#[repr(C)]
pub struct NativeCell {
    text: [u8; 32],
    fg: u32,
    bg: u32,
    bold: u32,
}

struct Engine {
    view: ViewState,
    metrics: Metrics,
    sources: BTreeMap<String, Snapshot>,
    terminal: Terminal<TestBackend>,
    cells: Vec<NativeCell>,
    elapsed: f64,
    sampled: f64,
    owner: std::thread::ThreadId,
}

impl Engine {
    fn new() -> Self {
        let mut config = Config {
            ticker: false,
            audio_reactive: false,
            fps: 15,
            ..Config::default()
        };
        let kinds = [
            Kind::System,
            Kind::Opsec,
            Kind::Wireframe,
            Kind::Matrix,
            Kind::Starfield,
            Kind::Plasma,
        ];
        let widgets = kinds
            .into_iter()
            .enumerate()
            .map(|(i, kind)| {
                let mut w = Widget::new(kind, &config);
                w.id = format!("saver-{i}");
                if kind == Kind::Opsec {
                    w.title = "OPSEC / VISUAL SIMULATION".into();
                }
                w
            })
            .collect();
        config.dashboards = vec![Dashboard {
            id: "saver".into(),
            name: "LOCAL LIVE / NO NETWORK / NO AUDIO".into(),
            layout: DeskLayout::CommandGrid,
            widgets,
        }];
        let view = ViewState {
            tick: 0,
            seed: 42,
            selected: 0,
            secondary: 1,
            paused: false,
            ascii: false,
            reduced_color: false,
            mode: Mode::Live,
            config,
            dashboard: 0,
            capacity: 12,
            screen: Screen::Dashboard,
            notice: "SCREEN SAVER / LOCAL TELEMETRY / OPSEC IS SIMULATED".into(),
            telemetry_pages: Default::default(),
            telemetry_ctrls: Default::default(),
            scope_modes: Default::default(),
            plasma_modes: Default::default(),
            plasma_salts: Default::default(),
            starfield_modes: Default::default(),
            starfield_salts: Default::default(),
            matrix_modes: Default::default(),
            matrix_salts: Default::default(),
            air_projections: Default::default(),
            opsec_ctrls: Default::default(),
            global_threat_ctrls: Default::default(),
            orbit_cameras: Default::default(),
            tracking: Default::default(),
            audio: Default::default(),
            signals: Default::default(),
        };
        Self {
            view,
            metrics: Metrics::new(),
            sources: BTreeMap::new(),
            terminal: Terminal::new(TestBackend::new(160, 54)).expect("memory backend"),
            cells: Vec::new(),
            elapsed: 0.0,
            sampled: 1.0,
            owner: std::thread::current().id(),
        }
    }

    fn frame(&mut self, cols: u16, rows: u16, cw: u16, ch: u16, dt: f64) -> bool {
        if self.owner != std::thread::current().id() {
            return false;
        }
        let (cols, rows) = (cols.clamp(40, 240), rows.clamp(20, 100));
        if self.terminal.backend().buffer().area.width != cols
            || self.terminal.backend().buffer().area.height != rows
        {
            self.terminal.backend_mut().resize(cols, rows);
            if self.terminal.autoresize().is_err() {
                return false;
            }
        }
        let dt = if dt.is_finite() {
            dt.clamp(0.0, 0.25)
        } else {
            0.0
        };
        self.elapsed += dt;
        self.sampled += dt;
        self.view.tick = (self.elapsed * 30.0) as u64;
        self.view.capacity = crate::ui::capacity(cols, rows);
        if self.sampled >= 1.0 {
            let mut snap = self.metrics.sample_with_tasks(false);
            if let Some(host) = snap.host.as_mut() {
                let host = Arc::make_mut(host);
                Arc::make_mut(&mut host.identity).hostname = "LOCAL MAC".into();
                host.tasks.clear();
                host.hardware.mounts.clear();
            }
            self.sources.insert("system".into(), snap);
            self.sampled = 0.0;
        }
        let pages = [
            crate::telemetry::Page::Overview,
            crate::telemetry::Page::Cpu,
            crate::telemetry::Page::Memory,
            crate::telemetry::Page::Gpu,
        ];
        self.view.telemetry_pages.insert(
            "saver-0".into(),
            pages[(self.elapsed as usize / 25) % pages.len()],
        );
        let ctrl = self.view.opsec_ctrls.entry("saver-1".into()).or_default();
        ctrl.mode = crate::opsec::OpsecMode::from_index((self.elapsed as u64 / 20 % 6) as u8);
        kitty::set_runtime_caps(GpuCaps {
            mode: GpuMode::KittyDirect,
            cell_w: cw.clamp(6, 32),
            cell_h: ch.clamp(12, 64),
        });
        if self
            .terminal
            .draw(|frame| {
                crate::ui::draw(frame, &self.view, &self.sources);
                // A saver has no interactive terminal commands.
                let footer = ratatui::layout::Rect::new(0, rows - 2, cols, 2);
                frame.render_widget(ratatui::widgets::Clear, footer);
                frame.render_widget(
                    ratatui::widgets::Paragraph::new("CYBERCENTER LIVE  /  LOCAL METRICS + VISUAL SIMULATIONS\nMOVE MOUSE OR PRESS A KEY TO RETURN TO macOS SIGN-IN")
                        .style(ratatui::style::Style::default().fg(ratatui::style::Color::Rgb(105, 195, 165)).bg(ratatui::style::Color::Rgb(7, 17, 18))),
                    footer,
                );
            })
            .is_err()
        {
            return false;
        }
        self.cells.clear();
        for cell in &self.terminal.backend().buffer().content {
            let mut text = [0; 32];
            let s = cell.symbol();
            let mut n = s.len().min(31);
            while !s.is_char_boundary(n) {
                n -= 1;
            }
            text[..n].copy_from_slice(&s.as_bytes()[..n]);
            let rgb = |color| {
                let c = crate::holo::color_rgb(color);
                u32::from_be_bytes([0, c[0], c[1], c[2]])
            };
            self.cells.push(NativeCell {
                text,
                fg: rgb(cell.fg),
                bg: rgb(cell.bg),
                bold: cell.modifier.contains(Modifier::BOLD) as u32,
            });
        }
        true
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn cc_saver_create() -> *mut c_void {
    Box::into_raw(Box::new(Engine::new())).cast()
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cc_saver_destroy(engine: *mut c_void) {
    if !engine.is_null() {
        drop(unsafe { Box::from_raw(engine.cast::<Engine>()) });
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cc_saver_frame(
    engine: *mut c_void,
    cols: u16,
    rows: u16,
    cw: u16,
    ch: u16,
    dt: f64,
) -> bool {
    let Some(engine) = (unsafe { engine.cast::<Engine>().as_mut() }) else {
        return false;
    };
    engine.frame(cols, rows, cw, ch, dt)
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cc_saver_cells(
    engine: *mut c_void,
    count: *mut usize,
) -> *const NativeCell {
    let Some(engine) = (unsafe { engine.cast::<Engine>().as_ref() }) else {
        return std::ptr::null();
    };
    if count.is_null() {
        return std::ptr::null();
    }
    unsafe {
        *count = engine.cells.len();
    }
    engine.cells.as_ptr()
}

type LayerCallback = unsafe extern "C" fn(*mut c_void, u16, u16, u16, u16, usize, usize, *const u8);
#[unsafe(no_mangle)]
pub unsafe extern "C" fn cc_saver_layers(context: *mut c_void, callback: LayerCallback) {
    kitty::visit_native_layers(|area, w, h, bytes| unsafe {
        callback(
            context,
            area.x,
            area.y,
            area.width,
            area.height,
            w,
            h,
            bytes.as_ptr(),
        );
    });
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn live_native_frame_has_real_metrics_and_pixel_layers() {
        let mut engine = Engine::new();
        assert!(engine.frame(160, 54, 12, 20, 0.1));
        assert_eq!(engine.cells.len(), 160 * 54);
        assert!(engine.sources["system"].host.is_some());
        let mut layers = 0;
        kitty::visit_native_layers(|_, w, h, rgba| {
            assert_eq!(rgba.len(), w * h * 4);
            layers += 1;
        });
        assert!(layers >= 4);
        let host = engine.sources["system"].host.as_ref().unwrap();
        assert_eq!(host.identity.hostname, "LOCAL MAC");
        assert!(host.tasks.is_empty());
        assert!(engine.frame(80, 30, 10, 20, f64::NAN));
        assert_eq!(engine.cells.len(), 80 * 30);
    }
}
