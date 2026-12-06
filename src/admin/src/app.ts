import express, { Request, Response, NextFunction } from 'express';
import cookieParser from 'cookie-parser';
import jwt from 'jsonwebtoken';
import { Pool } from 'pg';
import crypto from 'crypto';
import path from 'path';
import { log, requestLogger, registrarEventosDelProceso } from './logger';

registrarEventosDelProceso();

const app = express();
// No anunciar que el servidor es Express (header X-Powered-By): le da pistas a un atacante
app.disable('x-powered-by');
app.use(requestLogger);
app.use(express.json());

app.use(cookieParser());

// ── Configuración ──────────────────────────────────────────────────────────

// Secretos obligatorios: no tienen valor por defecto. Si falta alguno
// (o está vacío), admin no arranca (fail fast).
const REQUIRED_ENV = ['DB_PASSWORD', 'ADMIN_USERNAME', 'ADMIN_PASSWORD', 'ADMIN_JWT_SECRET'];

const missing = REQUIRED_ENV.filter((name) => !process.env[name]?.trim());
if (missing.length > 0) {
  log('ERROR', 'faltan variables de entorno obligatorias', {
    faltantes: missing,
    ayuda: 'En local: revisá el archivo .env (ver .env.example). En ECS: revisá los secretos inyectados en la task definition.',
  });
  process.exit(1);
}

const JWT_SECRET   = process.env.ADMIN_JWT_SECRET as string;
const ADMIN_USER   = process.env.ADMIN_USERNAME as string;
const ADMIN_PASS   = process.env.ADMIN_PASSWORD as string;
const DB_PASS      = process.env.DB_PASSWORD as string;

// Configuración no secreta: mantiene sus valores por defecto.
const DB_HOST      = process.env.DB_HOST             || 'db';
const DB_PORT      = Number.parseInt(process.env.DB_PORT    || '5432', 10);
const DB_USER      = process.env.DB_USER             || 'retail_user';

// connectionTimeoutMillis: si la base no contesta al conectar, pg corta a los
// 5 segundos y la consulta falla (llega al middleware de errores). Por defecto
// pg espera para siempre y el request queda colgado sin respuesta.
const catalogDb = new Pool({ host: DB_HOST, port: DB_PORT, database: 'catalogdb', user: DB_USER, password: DB_PASS, connectionTimeoutMillis: 5000 });
const ordersDb  = new Pool({ host: DB_HOST, port: DB_PORT, database: 'orders',    user: DB_USER, password: DB_PASS, connectionTimeoutMillis: 5000 });

// Si la base corta una conexión que está esperando en el pool (por ejemplo,
// Postgres se reinicia), pg emite el evento 'error'. Sin este listener, Node
// lo trata como un error no controlado y termina el proceso.
catalogDb.on('error', (err) => log('ERROR', 'conexión del pool de catalogdb perdida', { error: err.message }));
ordersDb.on('error',  (err) => log('ERROR', 'conexión del pool de orders perdida',    { error: err.message }));

// ── Manejo de errores en handlers async ────────────────────────────────────

// Express 4 no atrapa las promesas rechazadas de un handler async.
// Esta función envuelve el handler y, si la promesa falla, pasa el error
// a next(): así llega al middleware de errores del final del archivo.
type AsyncHandler = (req: Request, res: Response, next: NextFunction) => Promise<void>;
const conErrores = (fn: AsyncHandler) =>
  (req: Request, res: Response, next: NextFunction): void => {
    fn(req, res, next).catch(next);
  };

// ── Auth middleware ────────────────────────────────────────────────────────

function requireAuth(req: Request, res: Response, next: NextFunction): void {
  const token = req.cookies?.token as string | undefined;
  if (!token) { res.status(401).json({ error: 'Unauthorized' }); return; }
  try {
    jwt.verify(token, JWT_SECRET);
    next();
  } catch {
    res.status(401).json({ error: 'Invalid token' });
  }
}

// ── Auth routes ────────────────────────────────────────────────────────────

app.post('/auth/login', (req: Request, res: Response): void => {
  const { username = '', password = '' } = req.body as { username?: string; password?: string };

  // Pad buffers to same length before timing-safe compare to avoid length leak
  const pad = (a: Buffer, b: Buffer): [Buffer, Buffer] => {
    const len = Math.max(a.length, b.length);
    return [Buffer.concat([a, Buffer.alloc(len - a.length)]),
            Buffer.concat([b, Buffer.alloc(len - b.length)])];
  };

  const [u1, u2] = pad(Buffer.from(username), Buffer.from(ADMIN_USER));
  const [p1, p2] = pad(Buffer.from(password), Buffer.from(ADMIN_PASS));

  const userOk = crypto.timingSafeEqual(u1, u2) && username.length === ADMIN_USER.length;
  const passOk = crypto.timingSafeEqual(p1, p2) && password.length === ADMIN_PASS.length;

  if (!userOk || !passOk) {
    res.status(401).json({ error: 'Invalid credentials' });
    return;
  }

  const token = jwt.sign({ username }, JWT_SECRET, { expiresIn: '8h' });
  res.cookie('token', token, {
    httpOnly: true,
    sameSite: 'strict',
    maxAge: 8 * 3600 * 1000,
  });
  res.json({ ok: true });
});

app.post('/auth/logout', (_req: Request, res: Response): void => {
  res.clearCookie('token');
  res.json({ ok: true });
});

app.get('/auth/me', requireAuth, (_req: Request, res: Response): void => {
  res.json({ ok: true });
});

// ── Products CRUD ──────────────────────────────────────────────────────────

app.get('/admin/api/products', requireAuth, conErrores(async (_req: Request, res: Response): Promise<void> => {
  const { rows } = await catalogDb.query(`
    SELECT p.id, p.name, p.description, p.price,
           COALESCE(array_agg(pt.tag_name) FILTER (WHERE pt.tag_name IS NOT NULL), '{}') AS tags
    FROM products p
    LEFT JOIN product_tags pt ON p.id = pt.product_id
    GROUP BY p.id
    ORDER BY p.name
  `);
  res.json(rows);
}));

app.post('/admin/api/products', requireAuth, conErrores(async (req: Request, res: Response): Promise<void> => {
  const { name, description, price } = req.body as { name?: string; description?: string; price?: number };
  if (!name || price === undefined) { res.status(400).json({ error: 'name and price are required' }); return; }
  const id = crypto.randomUUID().replace(/-/g, '').slice(0, 26).toUpperCase();
  await catalogDb.query(
    'INSERT INTO products (id, name, description, price) VALUES ($1, $2, $3, $4)',
    [id, name.trim(), (description || '').trim(), price],
  );
  res.status(201).json({ id, name, description, price });
}));

app.put('/admin/api/products/:id', requireAuth, conErrores(async (req: Request, res: Response): Promise<void> => {
  const { name, description, price } = req.body as { name?: string; description?: string; price?: number };
  if (!name || price === undefined) { res.status(400).json({ error: 'name and price are required' }); return; }
  const { rowCount } = await catalogDb.query(
    'UPDATE products SET name=$1, description=$2, price=$3 WHERE id=$4',
    [name.trim(), (description || '').trim(), price, req.params.id],
  );
  if (!rowCount) { res.status(404).json({ error: 'Product not found' }); return; }
  res.json({ ok: true });
}));

app.delete('/admin/api/products/:id', requireAuth, conErrores(async (req: Request, res: Response): Promise<void> => {
  await catalogDb.query('DELETE FROM product_tags WHERE product_id = $1', [req.params.id]);
  await catalogDb.query('DELETE FROM products WHERE id = $1', [req.params.id]);
  res.json({ ok: true });
}));

// ── Orders (read-only) ─────────────────────────────────────────────────────

app.get('/admin/api/orders', requireAuth, conErrores(async (_req: Request, res: Response): Promise<void> => {
  const { rows } = await ordersDb.query(`
    SELECT o.id, o.created_at, o.first_name, o.last_name, o.email,
           o.address1, o.city, o.state, o.zip_code,
           COALESCE(
             json_agg(
               json_build_object(
                 'productId', oi.product_id,
                 'name',      oi.name,
                 'quantity',  oi.quantity,
                 'unitCost',  oi.unit_cost,
                 'totalCost', oi.total_cost
               )
             ) FILTER (WHERE oi.id IS NOT NULL), '[]'
           ) AS items
    FROM orders o
    LEFT JOIN order_items oi ON o.id = oi.order_id
    GROUP BY o.id
    ORDER BY o.created_at DESC
  `);
  res.json(rows);
}));

// ── Static + health ────────────────────────────────────────────────────────

app.get('/health', (_req: Request, res: Response): void => { res.send('OK'); });

app.use(express.static(path.join(__dirname, '../public')));
app.get('*', (_req: Request, res: Response): void => {
  res.sendFile(path.join(__dirname, '../public/index.html'));
});

// ── Middleware de errores ──────────────────────────────────────────────────

// Va al final, después de todas las rutas. Express lo reconoce como middleware
// de errores porque tiene 4 parámetros (err primero).
// - Errores del cliente (status 4xx, por ejemplo un JSON mal formado que
//   rechaza express.json()): se registran como WARN y se responde ese status.
// - Cualquier otro error (por ejemplo, la base no responde): se registra como
//   ERROR y se responde 500.
// Al cliente le llega un mensaje genérico: el detalle (host, puerto, SQL)
// queda en el log.
app.use((err: unknown, req: Request, res: Response, next: NextFunction): void => {
  const status = (err as { status?: unknown } | undefined)?.status;
  const esDelCliente = typeof status === 'number' && status >= 400 && status < 500;

  log(esDelCliente ? 'WARN' : 'ERROR', esDelCliente ? 'request inválido' : 'error en un request', {
    method: req.method,
    path: req.path,
    error: err instanceof Error ? err.stack ?? err.message : String(err),
  });

  if (res.headersSent) { next(err); return; }
  if (esDelCliente) {
    res.status(status).json({ error: 'Solicitud inválida' });
    return;
  }
  res.status(500).json({ error: 'Error interno del servidor' });
});

const port = Number.parseInt(process.env.PORT || '8080', 10);
app.listen(port, () => log('INFO', 'servidor escuchando', { port }));
