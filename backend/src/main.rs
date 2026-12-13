mod application;
mod domain;
mod http;
mod infrastructure;

use std::{
    env,
    future::Future,
    io::{Read, Write},
    net::{SocketAddr, TcpStream},
    sync::Arc,
    time::Duration,
};

use anyhow::{bail, Context};
use sqlx::postgres::PgPoolOptions;
use tokio::net::TcpListener;
use url::{Host, Url};

use application::{
    pets::OwnerPets, registration::Register, shared_profiles::SharedProfiles, Login,
};
use infrastructure::{Argon2Credentials, Postgres};

fn main() -> anyhow::Result<()> {
    if env::args().nth(1).as_deref() == Some("healthcheck") {
        return probe_readiness();
    }
    tokio::runtime::Builder::new_multi_thread()
        .enable_all()
        .build()?
        .block_on(serve())
}

async fn serve() -> anyhow::Result<()> {
    let production = match optional_env("MYPETS_PRODUCTION")?.as_deref() {
        None | Some("false") => false,
        Some("true") => true,
        _ => bail!("MYPETS_PRODUCTION must be true or false"),
    };
    let database_url = env::var("DATABASE_URL").context("DATABASE_URL is required")?;
    let address: SocketAddr = env::var("BIND_ADDRESS")
        .unwrap_or_else(|_| String::from("127.0.0.1:8080"))
        .parse()
        .context("BIND_ADDRESS must be an IP address and port")?;
    let public_origin = public_origin(production)?;
    let allow_loopback_web = optional_env("ALLOW_LOOPBACK_WEB")?.as_deref() == Some("true");
    let demo = (optional_env("DEMO_EMAIL")?, optional_env("DEMO_PASSWORD")?);
    if production {
        if allow_loopback_web || demo.0.is_some() || demo.1.is_some() {
            bail!("Production requires demo provisioning and loopback CORS to be disabled");
        }
        let database = Url::parse(&database_url).context("DATABASE_URL must be a valid URL")?;
        if !matches!(database.scheme(), "postgres" | "postgresql")
            || !database.password().is_some_and(|password| {
                password.len() >= 32
                    && password
                        .bytes()
                        .all(|byte| byte.is_ascii_alphanumeric() || b"-._~".contains(&byte))
            })
        {
            bail!("Production requires a PostgreSQL URL with a URL-safe password of at least 32 characters");
        }
    }

    let pool = PgPoolOptions::new()
        .max_connections(5)
        .acquire_timeout(Duration::from_secs(3))
        .connect(&database_url)
        .await
        .map_err(|_| anyhow::anyhow!("Could not connect to PostgreSQL"))?;
    sqlx::migrate!()
        .run(&pool)
        .await
        .map_err(|_| anyhow::anyhow!("PostgreSQL migrations failed"))?;

    let database = Postgres(pool.clone());
    match demo {
        (None, None) => {}
        (Some(email), Some(password))
            if !email.trim().is_empty()
                && email.trim().len() <= 254
                && (12..=1024).contains(&password.len()) =>
        {
            database
                .provision_demo_account(&email, password)
                .await
                .map_err(|_| anyhow::anyhow!("Could not provision demo account"))?;
        }
        _ => bail!("Set both DEMO_EMAIL and DEMO_PASSWORD (12–1024 bytes) or leave both empty"),
    }

    let credentials = Arc::new(Argon2Credentials::new().await?);
    let state = http::AppState {
        register: Register::new(database.clone(), credentials.clone()),
        login: Login::new(database.clone(), database.clone(), credentials),
        pets: OwnerPets::new(database.clone(), database.clone()),
        shared_profiles: SharedProfiles::new(database),
        public_origin,
    };
    let listener = TcpListener::bind(address).await?;
    println!("MyPets API listening on {}", listener.local_addr()?);
    axum::serve(
        listener,
        http::router(state, pool.clone(), allow_loopback_web, production),
    )
    .with_graceful_shutdown(shutdown_signal()?)
    .await?;
    pool.close().await;
    Ok(())
}

fn public_origin(production: bool) -> anyhow::Result<String> {
    let configured = match optional_env("PUBLIC_BASE_URL")? {
        Some(configured) => configured,
        None if production => bail!("PUBLIC_BASE_URL is required in production"),
        None => String::from("http://127.0.0.1:8080"),
    };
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
    if production
        && (url.scheme() != "https"
            || !matches!(url.host(), Some(Host::Domain(domain)) if domain.contains('.'))
            || url.port().is_some())
    {
        bail!("Production PUBLIC_BASE_URL must use HTTPS with a DNS hostname and the default port");
    }
    Ok(url.origin().ascii_serialization())
}

fn shutdown_signal() -> anyhow::Result<impl Future<Output = ()>> {
    #[cfg(unix)]
    let mut terminate = tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate())?;
    Ok(async move {
        #[cfg(unix)]
        tokio::select! {
            _ = tokio::signal::ctrl_c() => {},
            _ = terminate.recv() => {},
        }
        #[cfg(not(unix))]
        let _ = tokio::signal::ctrl_c().await;
    })
}

fn probe_readiness() -> anyhow::Result<()> {
    let address = SocketAddr::from(([127, 0, 0, 1], 8080));
    let deadline = Duration::from_secs(2);
    let mut stream = TcpStream::connect_timeout(&address, deadline)?;
    stream.set_read_timeout(Some(deadline))?;
    stream.set_write_timeout(Some(deadline))?;
    stream
        .write_all(b"GET /health/ready HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")?;
    let mut status = [0; 13];
    stream.read_exact(&mut status)?;
    if &status != b"HTTP/1.1 204 " {
        bail!("Backend is not ready");
    }
    Ok(())
}

fn optional_env(name: &str) -> anyhow::Result<Option<String>> {
    match env::var(name) {
        Ok(value) => Ok(Some(value).filter(|value| !value.is_empty())),
        Err(env::VarError::NotPresent) => Ok(None),
        Err(error) => Err(error.into()),
    }
}
