use std::time::Duration;

use anyhow::{anyhow, Context, Result};
use serde_json::Value;

use crate::config::{ApiConfig, Rank};

/// Gesamtzahl der Versuche pro API-Anfrage bei vorübergehenden Fehlern
const MAX_ATTEMPTS: u32 = 3;
/// Wartezeit zwischen zwei Versuchen
const RETRY_WAIT: Duration = Duration::from_secs(10);

/// Ergebnis eines einzelnen Versuchs: wiederholbar oder endgültig
enum Failure {
    Retry(anyhow::Error),
    Fatal(anyhow::Error),
}

/// Vorübergehend: Timeout/Verbindungsfehler, 429 und 5xx. Die API meldet gelegentlich
/// auch bei gültigem Schlüssel `500 {"error":"Authentication Error"}`.
fn is_retryable_status(status: reqwest::StatusCode) -> bool {
    status.is_server_error() || status == reqwest::StatusCode::TOO_MANY_REQUESTS
}

pub struct ApiProblem {
    pub id: Option<String>,
    pub rank_display: Option<String>,
    pub description: Option<String>,
    pub sgf: String,
}

pub async fn fetch_problem(
    client: &reqwest::Client,
    api: &ApiConfig,
    key: &str,
    rank: Rank,
) -> Result<ApiProblem> {
    let mut attempt = 1;
    loop {
        match fetch_once(client, api, key, rank).await {
            Ok(problem) => return Ok(problem),
            Err(Failure::Fatal(e)) => return Err(e),
            Err(Failure::Retry(e)) if attempt >= MAX_ATTEMPTS => {
                return Err(e.context(format!("aufgegeben nach {attempt} Versuch(en)")));
            }
            Err(Failure::Retry(e)) => {
                eprintln!("  API-Versuch {attempt}/{MAX_ATTEMPTS} fehlgeschlagen: {e:#}");
                println!(
                    "  Neuer API-Versuch in {} Sekunden ...",
                    RETRY_WAIT.as_secs()
                );
                tokio::time::sleep(RETRY_WAIT).await;
                attempt += 1;
            }
        }
    }
}

async fn fetch_once(
    client: &reqwest::Client,
    api: &ApiConfig,
    key: &str,
    rank: Rank,
) -> Result<ApiProblem, Failure> {
    let mut req = client
        .get(&api.url)
        .query(&[
            (api.rank_param.as_str(), rank.display()),
            (api.user_id_param.as_str(), api.user_id.clone()),
        ])
        .header("x-rapidapi-key", key);
    if let Some(host) = &api.host {
        req = req.header("x-rapidapi-host", host);
    }

    let resp = req
        .send()
        .await
        .map_err(|e| Failure::Retry(anyhow::Error::new(e).context("API-Anfrage fehlgeschlagen")))?;
    let status = resp.status();
    let body = resp
        .text()
        .await
        .map_err(|e| Failure::Retry(anyhow::Error::new(e).context("API-Antwort nicht lesbar")))?;
    if !status.is_success() {
        let err = anyhow!("API antwortete mit {status}: {body}");
        return Err(if is_retryable_status(status) {
            Failure::Retry(err)
        } else {
            Failure::Fatal(err)
        });
    }

    let json: Value = serde_json::from_str(&body)
        .with_context(|| format!("API-Antwort ist kein JSON: {body}"))
        .map_err(Failure::Fatal)?;
    let obj = find_problem_object(&json)
        .ok_or_else(|| anyhow!("Antwort enthält kein Feld 'sgf_content': {body}"))
        .map_err(Failure::Fatal)?;

    let text = |k: &str| obj.get(k).and_then(Value::as_str).map(str::to_owned);
    Ok(ApiProblem {
        id: text("id"),
        rank_display: text("rank_display"),
        description: text("description"),
        sgf: text("sgf_content").expect("von find_problem_object geprüft"),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use reqwest::StatusCode;

    #[test]
    fn server_errors_and_rate_limit_are_retried() {
        assert!(is_retryable_status(StatusCode::INTERNAL_SERVER_ERROR));
        assert!(is_retryable_status(StatusCode::BAD_GATEWAY));
        assert!(is_retryable_status(StatusCode::TOO_MANY_REQUESTS));
    }

    #[test]
    fn client_errors_are_final() {
        assert!(!is_retryable_status(StatusCode::UNAUTHORIZED));
        assert!(!is_retryable_status(StatusCode::FORBIDDEN));
        assert!(!is_retryable_status(StatusCode::NOT_FOUND));
    }
}

/// Findet das Objekt mit `sgf_content`; toleriert Arrays und Wrapper wie `data`.
fn find_problem_object(v: &Value) -> Option<&Value> {
    match v {
        Value::Object(map) => {
            if map.get("sgf_content").is_some_and(Value::is_string) {
                return Some(v);
            }
            map.values().find_map(find_problem_object)
        }
        Value::Array(items) => items.iter().find_map(find_problem_object),
        _ => None,
    }
}
