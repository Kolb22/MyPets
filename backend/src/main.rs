mod application;
mod domain;
mod http;
mod infrastructure;

use std::{env, net::SocketAddr, sync::Arc};

use anyhow::{bail, Context};
use sqlx::postgres::PgPoolOptions;
use tokio::net::TcpListener;
use url::Url;

use application::{
    pets::OwnerPets, registration::Register, shared_profiles::SharedProfiles, Login,
};
use infrastructure::{Argon2Credentials, Postgres};

#[tokio::main]
async fn main() -> anyhow::Result<()> {
    let database_url = env::var("DATABASE_URL").context("DATABASE_URL is required")?;
    let address: SocketAddr = env::var("BIND_ADDRESS")
        .unwrap_or_else(|_| String::from("127.0.0.1:8080"))
        .parse()
        .context("BIND_ADDRESS must be an IP address and port")?;
    let public_origin = public_origin()?;
    let allow_loopback_web = optional_env("ALLOW_LOOPBACK_WEB")?.as_deref() == Some("true");

    let pool = PgPoolOptions::new()
        .max_connections(5)
        .connect(&database_url)
        .await
        .context("Could not connect to PostgreSQL")?;
    sqlx::migrate!()
        .run(&pool)
        .await
        .context("Migrations failed")?;

    let database = Postgres(pool);
    match (optional_env("DEMO_EMAIL")?, optional_env("DEMO_PASSWORD")?) {
        (None, None) => {}
        (Some(email), Some(password))
            if !email.trim().is_empty()
                && email.trim().len() <= 254
                && (12..=1024).contains(&password.len()) =>
        {
            database.provision_demo_account(&email, password).await?;
        }
        _ => bail!("Set both DEMO_EMAIL and DEMO_PASSWORD (12–1024 bytes) or leave both empty"),
    }

    let credentials = Arc::new(Argon2Credentials::new().await?);
    let register = Register::new(database.clone(), credentials.clone());
    let login = Login::new(database.clone(), database.clone(), credentials);
    let pets = OwnerPets::new(database.clone(), database.clone());
    let shared_profiles = SharedProfiles::new(database);
    let listener = TcpListener::bind(address).await?;
    println!("MyPets API listening on {}", listener.local_addr()?);
    axum::serve(
        listener,
        http::router(
            login,
            register,
            pets,
            shared_profiles,
            public_origin,
            allow_loopback_web,
        ),
    )
    .await?;
    Ok(())
}

fn public_origin() -> anyhow::Result<String> {
    let configured =
        optional_env("PUBLIC_BASE_URL")?.unwrap_or_else(|| String::from("http://127.0.0.1:8080"));
    let url = Url::parse(&configured).context("PUBLIC_BASE_URL must be a valid URL")?;
    if !matches!(url.scheme(), "http" | "https")
        || url.host().is_none()
        || !url.username().is_empty()
        || url.password().is_some()
        || url.path() != "/"
        || url.query().is_some()
        || url.fragment().is_some()
    {
        bail!("PUBLIC_BASE_URL must be an HTTP or HTTPS origin without credentials, path, query, or fragment");
    }
    Ok(url.origin().ascii_serialization())
}

fn optional_env(name: &str) -> anyhow::Result<Option<String>> {
    match env::var(name) {
        Ok(value) => Ok(Some(value).filter(|value| !value.is_empty())),
        Err(env::VarError::NotPresent) => Ok(None),
        Err(error) => Err(error.into()),
    }
}
