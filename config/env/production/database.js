// path: ./config/env/production/database.js
// Uses DATABASE_URL if set (old Heroku setup). Otherwise uses the DATABASE_*
// values from .env (Hetzner Docker setup). Also lets `strapi build` run inside
// Docker, where no database env vars exist yet.

const { parse } = require("pg-connection-string");

module.exports = ({ env }) => {
  if (env("DATABASE_URL")) {
    const { host, port, database, user, password } = parse(env("DATABASE_URL"));
    return {
      connection: {
        client: "postgres",
        connection: { host, port, database, user, password, ssl: { rejectUnauthorized: false } },
        debug: false,
      },
    };
  }

  return {
    connection: {
      client: "postgres",
      connection: {
        host: env("DATABASE_HOST", "strapiDB"),
        port: env.int("DATABASE_PORT", 5432),
        database: env("DATABASE_NAME", "strapi"),
        user: env("DATABASE_USERNAME", "strapi"),
        password: env("DATABASE_PASSWORD"),
        ssl: env.bool("DATABASE_SSL", false),
      },
      debug: false,
    },
  };
};
