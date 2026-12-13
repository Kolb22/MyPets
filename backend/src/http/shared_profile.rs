use std::{sync::Arc, time::Duration};

use axum::{
    extract::{rejection::PathRejection, Path, State},
    http::{header, StatusCode},
    response::{Html, IntoResponse, Response},
};

use super::AppState;

pub(super) async fn show(
    State(state): State<Arc<AppState>>,
    token: Result<Path<String>, PathRejection>,
) -> Response {
    let Ok(Path(token)) = token else {
        return unavailable();
    };

    match tokio::time::timeout(Duration::from_secs(10), state.shared_profiles.find(&token)).await {
        Ok(Ok(Some(profile))) => {
            let mut content = String::new();
            for (id, title, value) in [
                (
                    "feeding",
                    "Feeding instructions",
                    profile.feeding_instructions,
                ),
                ("routines", "Routines", profile.routines),
                (
                    "medication",
                    "Medication instructions",
                    profile.medication_instructions,
                ),
            ] {
                if let Some(text) = value {
                    content.push_str(&format!(
                        "<section aria-labelledby=\"{id}\"><h2 id=\"{id}\">{title}</h2><p>{}</p></section>",
                        escape(&text)
                    ));
                }
            }
            if let Some(contact) = profile.emergency_contact {
                content.push_str(&format!(
                    "<section aria-labelledby=\"contact\"><h2 id=\"contact\">Emergency contact</h2><p>{}<br>{}</p></section>",
                    escape(&contact.name),
                    escape(&contact.phone),
                ));
            }
            page(StatusCode::OK, &profile.name, &content)
        }
        Ok(Ok(None)) => unavailable(),
        _ => {
            eprintln!("Could not load a shared pet profile");
            page(
                StatusCode::INTERNAL_SERVER_ERROR,
                "Profile temporarily unavailable",
                "<p>Please try opening the link again later.</p>",
            )
        }
    }
}

fn unavailable() -> Response {
    page(
        StatusCode::NOT_FOUND,
        "Link unavailable",
        "<p>Ask the pet owner for a new link.</p>",
    )
}

fn page(status: StatusCode, heading: &str, body: &str) -> Response {
    let title = escape(heading);
    let style = include_str!("shared_profile.css");
    let html = format!(
        r#"<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{title} | MyPets</title>
  <style>{style}</style>
</head>
<body>
  <main>
    <h1>{title}</h1>
    {body}
  </main>
</body>
</html>"#
    );

    (
        status,
        [
            (header::CACHE_CONTROL, "no-store"),
            (header::REFERRER_POLICY, "no-referrer"),
            (header::X_CONTENT_TYPE_OPTIONS, "nosniff"),
            (header::HeaderName::from_static("x-robots-tag"), "noindex"),
            (
                header::CONTENT_SECURITY_POLICY,
                "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'",
            ),
        ],
        Html(html),
    )
        .into_response()
}

fn escape(text: &str) -> String {
    let mut result = String::with_capacity(text.len());
    for character in text.chars() {
        match character {
            '&' => result.push_str("&amp;"),
            '<' => result.push_str("&lt;"),
            '>' => result.push_str("&gt;"),
            '"' => result.push_str("&quot;"),
            '\'' => result.push_str("&#39;"),
            _ => result.push(character),
        }
    }
    result
}
