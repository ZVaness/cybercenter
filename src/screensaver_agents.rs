use ratatui::{
    Frame,
    layout::Rect,
    style::{Color, Style},
    widgets::{Clear, Paragraph},
};
use serde::Deserialize;

#[derive(Default, Deserialize)]
pub struct AgentSnapshot {
    #[serde(default)]
    generated_at: u64,
    #[serde(default)]
    agents: Vec<AgentRow>,
    codex_recent_15m: Option<u64>,
}

#[derive(Deserialize)]
struct AgentRow {
    name: String,
    processes: u64,
    cpu: Option<f64>,
    memory_mib: Option<f64>,
    available: bool,
}

impl AgentSnapshot {
    fn fresh(&self, now: u64) -> bool {
        self.generated_at > 0
            && self.generated_at <= now.saturating_add(30)
            && now.saturating_sub(self.generated_at) <= 90
    }
    fn lines(&self, now: u64) -> Vec<String> {
        if !self.fresh(now) {
            return vec![
                "AGENT DATA UNAVAILABLE / STALE".into(),
                "Waiting for local telemetry collector".into(),
                "No task status is inferred.".into(),
            ];
        }
        let mut lines = vec![
            format!(
                "LOCAL SNAPSHOT / {}s AGO",
                now.saturating_sub(self.generated_at)
            ),
            "".into(),
            "PROCESS GROUP      CPU        RAM".into(),
        ];
        for row in self
            .agents
            .iter()
            .filter(|row| {
                matches!(
                    row.name.as_str(),
                    "Codex app" | "Codex CLI" | "Octa gateway" | "Ollama"
                )
            })
            .take(4)
        {
            let state = if !row.available {
                "UNAVAILABLE"
            } else if row.processes > 0 {
                "RUNNING"
            } else {
                "STOPPED"
            };
            let number = |value: Option<f64>, suffix: &str| {
                value
                    .filter(|v| v.is_finite() && *v >= 0.0)
                    .map_or_else(|| "--".into(), |v| format!("{v:.1}{suffix}"))
            };
            let cpu = number(row.cpu, "%");
            let memory = number(row.memory_mib.map(|v| v / 1024.0), "GiB");
            lines.push(format!("{:<15} {:>7} {:>9}", row.name, cpu, memory));
            lines.push(format!("  {state} / {} processes", row.processes));
        }
        lines.push("".into());
        lines.push(format!(
            "Chats updated <15m: {}",
            self.codex_recent_15m
                .map_or_else(|| "UNAVAILABLE".into(), |n| n.to_string())
        ));
        lines.push("CPU: 100% = one logical core".into());
        lines.push("RAM: summed RSS, shared pages overlap".into());
        lines.push("Running process != active AI task".into());
        lines
    }
}

pub fn draw(frame: &mut Frame, rect: Rect, data: &AgentSnapshot) {
    frame.render_widget(Clear, rect);
    let inner = crate::holo::hud::plate(
        frame,
        rect,
        "03 AI AGENTS / LOCAL",
        "HOST",
        Color::Rgb(106, 215, 177),
        false,
        false,
    );
    let text = data.lines(crate::model::now()).join("\n");
    frame.render_widget(
        Paragraph::new(text).style(
            Style::default()
                .fg(Color::Rgb(144, 217, 191))
                .bg(Color::Rgb(10, 23, 24)),
        ),
        inner,
    );
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn stale_and_future_snapshots_do_not_claim_running_agents() {
        for generated_at in [0, 100, 9999] {
            let s = AgentSnapshot {
                generated_at,
                ..Default::default()
            };
            assert!(!s.fresh(1000));
            assert!(s.lines(1000)[0].contains("UNAVAILABLE"));
        }
    }
    #[test]
    fn unknown_labels_are_not_rendered_and_task_activity_is_not_inferred() {
        let s: AgentSnapshot = serde_json::from_str(r#"{"generated_at":1000,"agents":[{"name":"Codex CLI","processes":2,"cpu":130.0,"memory_mib":512.0,"available":true},{"name":"private task title","processes":1,"cpu":1.0,"memory_mib":1.0,"available":true}],"codex_recent_15m":3}"#).unwrap();
        let text = s.lines(1005).join("\n");
        assert!(text.contains("130.0%"));
        assert!(text.contains("RUNNING / 2 processes"));
        assert!(!text.contains("private task title"));
        assert!(text.contains("!= active AI task"));
    }
}
