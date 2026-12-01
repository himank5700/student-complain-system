const path = require('path');
const mysql = require('mysql2/promise');
const { Pool: PgPool } = require('pg');
const postgresSchemaSql = require('./postgresSchema');

require('dotenv').config({ path: path.resolve(__dirname, '../../.env') });
// Also fallback to root .env if running from workspace root
require('dotenv').config({ path: path.resolve(__dirname, '../../../.env') });

const pgConnectionString = process.env.DATABASE_URL || process.env.POSTGRES_URL;
const isPostgres = Boolean(pgConnectionString);

let pool;

if (isPostgres) {
  const pgPool = new PgPool({
    connectionString: pgConnectionString,
    max: parseInt(process.env.DB_CONNECTION_LIMIT, 10) || (process.env.VERCEL ? 5 : 10),
    ssl: { rejectUnauthorized: false }
  });

  let schemaInitPromise = null;

  /**
   * Ensure PostgreSQL tables and demo seed records exist (idempotent, lock-safe).
   */
  async function ensurePostgresSchema() {
    if (!schemaInitPromise) {
      schemaInitPromise = (async () => {
        const client = await pgPool.connect();
        try {
          await client.query('BEGIN');
          await client.query('SELECT pg_advisory_xact_lock(72638491)');

          const { rows } = await client.query("SELECT to_regclass('public.users') AS users_table");
          if (!rows[0].users_table) {
            await client.query(postgresSchemaSql);
          }

          await client.query('COMMIT');
        } catch (err) {
          await client.query('ROLLBACK').catch(() => {});
          schemaInitPromise = null;
          throw err;
        } finally {
          client.release();
        }
      })();
    }
    return schemaInitPromise;
  }

  /**
   * Translate MySQL-style `?` placeholders and `LIKE` to PostgreSQL `$1, $2...` and `ILIKE`.
   */
  function translateSqlForPostgres(sql) {
    let paramIndex = 0;
    let pgSql = sql
      .replace(/\bLIKE\s+\?/gi, 'ILIKE ?')
      .replace(/\?/g, () => `$${++paramIndex}`);

    if (/^\s*INSERT\s+/i.test(pgSql) && !/\bRETURNING\b/i.test(pgSql)) {
      pgSql = `${pgSql.trim().replace(/;$/, '')} RETURNING id`;
    }
    return pgSql;
  }

  async function runPgQuery(sql, params = []) {
    await ensurePostgresSchema();
    const pgSql = translateSqlForPostgres(sql);
    const result = await pgPool.query(pgSql, params);

    if (/^\s*INSERT\s+/i.test(sql)) {
      return [{ insertId: result.rows[0] ? result.rows[0].id : undefined, affectedRows: result.rowCount }];
    }
    if (/^\s*(UPDATE|DELETE)\s+/i.test(sql)) {
      return [{ affectedRows: result.rowCount }];
    }
    return [result.rows, result.fields];
  }

  pool = {
    query: runPgQuery,
    execute: runPgQuery,
    getConnection: async () => {
      const client = await pgPool.connect();
      return { release: () => client.release() };
    }
  };
} else {
  /**
   * MySQL Connection Pool Configuration (Docker / Local MySQL)
   */
  const poolConfig = {
    host: process.env.DB_HOST || 'localhost',
    port: parseInt(process.env.DB_PORT, 10) || 3306,
    user: process.env.DB_USER || 'root',
    password: process.env.DB_PASSWORD || '',
    database: process.env.DB_NAME || 'student_complaint_system',
    waitForConnections: true,
    connectionLimit: parseInt(process.env.DB_CONNECTION_LIMIT, 10) || (process.env.VERCEL ? 5 : 10),
    queueLimit: 0,
    enableKeepAlive: true,
    keepAliveInitialDelay: 0
  };

  if (process.env.DB_SSL === 'true') {
    poolConfig.ssl = {
      rejectUnauthorized: process.env.DB_SSL_REJECT_UNAUTHORIZED !== 'false'
    };
  }

  pool = mysql.createPool(poolConfig);
}

/**
 * Test the database connection and log connection status
 */
async function testConnection() {
  try {
    await pool.query('SELECT 1');
    const engine = isPostgres ? 'PostgreSQL (Neon)' : `MySQL (${process.env.DB_NAME || 'student_complaint_system'})`;
    console.log(`[Database] Connected successfully to ${engine}`);
    return true;
  } catch (error) {
    console.error('[Database] Connection failed:', error.message);
    return false;
  }
}

module.exports = {
  pool,
  testConnection
};
