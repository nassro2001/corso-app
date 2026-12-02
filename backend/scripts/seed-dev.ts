import pg from 'pg';

// Transporteurs FICTIFS autour d'Abidjan, pour essayer les offres en local en
// attendant l'appli transporteur : npm run db:seed:dev
// Relançable : remplace les transporteurs fictifs (is_demo) et rien d'autre.
if (process.env.NODE_ENV === 'production') {
  throw new Error('Données fictives interdites en production');
}
const host = new URL(process.env.DATABASE_URL ?? 'postgres://localhost')
  .hostname;
if (!['localhost', '127.0.0.1', '[::1]', 'db'].includes(host)) {
  throw new Error(`Données fictives réservées à la base locale (pas ${host})`);
}

// Tarif : [véhicule, base, par km, par manutentionnaire, 15 min d'attente]
type Tariff = [string, number, number, number, number];
const carriers: {
  name: string;
  short: string;
  at: [number, number];
  rating: number | null;
  trips: number;
  tariffs: Tariff[];
}[] = [
  {
    name: 'Koffi Yao',
    short: 'Koffi',
    at: [5.301, -3.995],
    rating: 4.8,
    trips: 312,
    tariffs: [['TRUCK_3_5T', 12000, 1800, 3000, 1000]],
  },
  {
    name: 'Aminata Traoré',
    short: 'Aminata',
    at: [5.336, -4.067],
    rating: 4.6,
    trips: 97,
    tariffs: [
      ['VAN', 8500, 1100, 2500, 750],
      ['TRUCK_3_5T', 13500, 1700, 3500, 1000],
    ],
  },
  {
    name: 'Trans Lagune',
    short: 'Trans Lagune',
    at: [5.279, -4.01],
    rating: 4.9,
    trips: 845,
    tariffs: [
      ['TRUCK_5T', 17000, 2400, 2500, 1500],
      ['TRUCK_10T', 27000, 3600, 2500, 2000],
    ],
  },
  {
    name: 'Ibrahim Koné',
    short: 'Ibrahim',
    at: [5.342, -4.079],
    rating: 4.3,
    trips: 41,
    tariffs: [
      ['TRICYCLE', 2500, 450, 2000, 250],
      ['PICKUP', 6000, 850, 2500, 500],
    ],
  },
  {
    name: 'Déménagements Palmeraie',
    short: 'Palmeraie',
    at: [5.372, -3.952],
    rating: 4.7,
    trips: 268,
    tariffs: [
      ['VAN', 9000, 1200, 2000, 750],
      ['TRUCK_3_5T', 14000, 1900, 2000, 1000],
      ['TRUCK_5T', 18500, 2500, 2000, 1250],
    ],
  },
  {
    name: 'Serge Kouassi',
    short: 'Serge',
    at: [5.418, -4.02],
    rating: null, // nouveau : pas encore noté
    trips: 0,
    tariffs: [
      ['PICKUP', 5500, 800, 2000, 500],
      ['TRUCK_10T', 24000, 3700, 3000, 2000],
    ],
  },
];

const client = new pg.Client({ connectionString: process.env.DATABASE_URL });
await client.connect();
try {
  await client.query('BEGIN');
  await client.query('DELETE FROM carriers.carriers WHERE is_demo');
  for (const c of carriers) {
    const { rows } = await client.query<{ id: string }>(
      `INSERT INTO carriers.carriers
         (display_name, short_name, status, available, lat, lng, rating, trips, is_demo)
       VALUES ($1, $2, 'approved', true, $3, $4, $5, $6, true) RETURNING id`,
      [c.name, c.short, ...c.at, c.rating, c.trips],
    );
    for (const t of c.tariffs) {
      await client.query(
        `INSERT INTO carriers.tariffs
           (carrier_id, vehicle, base_fare, per_km, handling_per_person, waiting_per_15min)
         VALUES ($1, $2, $3, $4, $5, $6)`,
        [rows[0].id, ...t],
      );
    }
  }
  await client.query('COMMIT');
  console.log(
    `${carriers.length} transporteurs fictifs créés autour d'Abidjan.`,
  );
} catch (error) {
  await client.query('ROLLBACK');
  throw error;
} finally {
  await client.end();
}
