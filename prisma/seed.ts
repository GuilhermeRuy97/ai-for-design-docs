import { PrismaClient, OrderStatus, UserRole } from '@prisma/client';
import bcrypt from 'bcrypt';

const prisma = new PrismaClient();

const ADMIN_PASSWORD = 'admin123';
const OPERATOR_PASSWORD = 'operator123';

const customersSeed = [
  {
    name: 'Mariana Smith',
    email: 'mariana.smith@example.com',
    phone: '+1551987654321',
    document: '123-45-6789',
    address: {
      street: 'Acacia Street',
      number: '125',
      city: 'Austin',
      state: 'TX',
      zipCode: '78701',
    },
  },
  {
    name: 'Rafael Perry',
    email: 'rafael.perry@example.com',
    phone: '+1552976543210',
    document: '987-65-4321',
    address: {
      street: 'Atlantic Avenue',
      number: '2000',
      city: 'Miami',
      state: 'FL',
      zipCode: '33139',
    },
  },
  {
    name: 'Camila Costa',
    email: 'camila.costa@example.com',
    phone: '+1553965432109',
    document: '456-78-9123',
    address: {
      street: 'Bay Street',
      number: '870',
      city: 'Atlanta',
      state: 'GA',
      zipCode: '30303',
    },
  },
  {
    name: 'John Almeida',
    email: 'john.almeida@example.com',
    phone: '+1554954321098',
    document: '321-65-4987',
    address: {
      street: 'Seventh Avenue',
      number: '3401',
      city: 'Portland',
      state: 'OR',
      zipCode: '97205',
    },
  },
  {
    name: 'Beatriz Lima',
    email: 'beatriz.lima@example.com',
    phone: '+1555943210987',
    document: '654-98-7321',
    address: {
      street: 'Oak Street',
      number: '1234',
      city: 'Denver',
      state: 'CO',
      zipCode: '80202',
    },
  },
  {
    name: 'Atlas Commercial Logistics LLC',
    email: 'contact@atlascommercial.example.com',
    phone: '+1551932109876',
    document: '12-3456789',
    address: {
      street: 'Market Street',
      number: '5500',
      city: 'Chicago',
      state: 'IL',
      zipCode: '60601',
    },
  },
  {
    name: 'Thiago Ferreira',
    email: 'thiago.ferreira@example.com',
    phone: '+1557921098765',
    document: '741-85-2963',
    address: {
      street: 'Canal Street',
      number: '620',
      city: 'New Orleans',
      state: 'LA',
      zipCode: '70112',
    },
  },
  {
    name: 'Northeast Distributor Inc.',
    email: 'purchasing@northeastdist.example.com',
    phone: '+1558910987654',
    document: '98-7654321',
    address: {
      street: 'Harbor Avenue',
      number: '4500',
      city: 'Boston',
      state: 'MA',
      zipCode: '02108',
    },
  },
  {
    name: 'Patricia Nogueira',
    email: 'patricia.nogueira@example.com',
    phone: '+1556909876543',
    document: '159-35-7486',
    address: {
      street: 'Central Avenue',
      number: '880',
      city: 'Phoenix',
      state: 'AZ',
      zipCode: '85001',
    },
  },
  {
    name: 'Eduardo Ribeiro',
    email: 'eduardo.ribeiro@example.com',
    phone: '+1558908765432',
    document: '852-74-1963',
    address: {
      street: 'Ocean Avenue',
      number: '2300',
      city: 'San Diego',
      state: 'CA',
      zipCode: '92101',
    },
  },
];

const productsSeed = [
  { sku: 'NB-DELL-001', name: 'Dell Inspiron 15 Laptop', description: '15.6" laptop, Intel i5, 16GB RAM, 512GB SSD', priceCents: 459900, stockQuantity: 25 },
  { sku: 'NB-LEN-002', name: 'Lenovo ThinkPad E14 Laptop', description: '14" laptop, Intel i7, 32GB RAM, 1TB SSD', priceCents: 689900, stockQuantity: 12 },
  { sku: 'MON-LG-001', name: 'LG UltraWide 29" Monitor', description: '29" 21:9 monitor, IPS, 100Hz', priceCents: 189900, stockQuantity: 40 },
  { sku: 'MON-DEL-002', name: 'Dell 27" 4K Monitor', description: '27" UHD 4K IPS USB-C monitor', priceCents: 279900, stockQuantity: 18 },
  { sku: 'KEY-LOG-001', name: 'Logitech MX Keys Keyboard', description: 'Wireless backlit keyboard, US layout', priceCents: 89900, stockQuantity: 60 },
  { sku: 'MOU-LOG-002', name: 'Logitech MX Master 3S Mouse', description: 'Wireless ergonomic mouse, 8000 DPI', priceCents: 69900, stockQuantity: 75 },
  { sku: 'HEAD-JBL-001', name: 'JBL Quantum 400 Headset', description: 'Gaming headset with microphone, USB', priceCents: 49900, stockQuantity: 50 },
  { sku: 'WCAM-LOG-001', name: 'Logitech C920 Webcam', description: 'Full HD 1080p webcam with microphone', priceCents: 54900, stockQuantity: 35 },
  { sku: 'DOCK-DEL-001', name: 'Dell WD19 Dock Station', description: 'USB-C dock station 130W', priceCents: 169900, stockQuantity: 14 },
  { sku: 'SSD-SAM-001', name: 'Samsung 980 Pro 1TB SSD', description: 'NVMe M.2 PCIe 4.0 SSD', priceCents: 89900, stockQuantity: 80 },
  { sku: 'RAM-CRU-001', name: 'Crucial 16GB DDR4 Memory', description: 'DDR4 RAM 3200MHz', priceCents: 32900, stockQuantity: 100 },
  { sku: 'CABLE-USC-001', name: 'Anker USB-C 2m Cable', description: 'USB-C to USB-C cable 100W', priceCents: 12900, stockQuantity: 200 },
  { sku: 'HUB-AN-001', name: 'Anker USB-C 7-in-1 Hub', description: 'Multifunction USB-C hub, 7 ports', priceCents: 29900, stockQuantity: 45 },
  { sku: 'STND-NB-001', name: 'Ergonomic Laptop Stand', description: 'Adjustable aluminum stand', priceCents: 15900, stockQuantity: 90 },
  { sku: 'CHR-FX-001', name: 'FlexForm Ergonomic Chair', description: 'Office chair with lumbar support', priceCents: 219900, stockQuantity: 22 },
  { sku: 'PRT-HP-001', name: 'HP LaserJet Pro Printer', description: 'Monochrome laser printer', priceCents: 159900, stockQuantity: 16 },
  { sku: 'TONER-HP-001', name: 'HP 105A Original Toner', description: 'Black toner for LaserJet', priceCents: 39900, stockQuantity: 70 },
  { sku: 'PAP-A4-001', name: 'Office A4 Paper Ream 500 sheets', description: 'A4 copy paper 75g', priceCents: 3290, stockQuantity: 300 },
  { sku: 'NBK-MOL-001', name: 'Moleskine Classic Notebook', description: 'Hardcover notebook, 240 pages', priceCents: 14900, stockQuantity: 120 },
  { sku: 'PEN-PLT-001', name: 'Pilot G2 Black Pen', description: '0.7mm gel pen - box of 12', priceCents: 7990, stockQuantity: 250 },
];

async function reserveOrderNumber(): Promise<string> {
  return prisma.$transaction(async (tx) => {
    const seq = await tx.orderNumberSequence.upsert({
      where: { id: 1 },
      create: { id: 1, nextValue: 2 },
      update: { nextValue: { increment: 1 } },
      select: { nextValue: true },
    });
    const current = seq.nextValue - 1;
    return `ORD-${String(current).padStart(6, '0')}`;
  });
}

async function main(): Promise<void> {
  // eslint-disable-next-line no-console
  console.log('Cleaning existing data...');
  await prisma.orderStatusHistory.deleteMany();
  await prisma.orderItem.deleteMany();
  await prisma.order.deleteMany();
  await prisma.product.deleteMany();
  await prisma.customer.deleteMany();
  await prisma.user.deleteMany();
  await prisma.orderNumberSequence.deleteMany();

  // eslint-disable-next-line no-console
  console.log('Seeding users...');
  const adminPasswordHash = await bcrypt.hash(ADMIN_PASSWORD, 10);
  const operatorPasswordHash = await bcrypt.hash(OPERATOR_PASSWORD, 10);

  const admin = await prisma.user.create({
    data: {
      email: 'admin@oms.local',
      name: 'System Administrator',
      passwordHash: adminPasswordHash,
      role: UserRole.ADMIN,
    },
  });

  const operator = await prisma.user.create({
    data: {
      email: 'operator@oms.local',
      name: 'Default Operator',
      passwordHash: operatorPasswordHash,
      role: UserRole.OPERATOR,
    },
  });

  // eslint-disable-next-line no-console
  console.log('Seeding customers...');
  const customers = await Promise.all(
    customersSeed.map((c) => prisma.customer.create({ data: c })),
  );

  // eslint-disable-next-line no-console
  console.log('Seeding products...');
  const products = await Promise.all(
    productsSeed.map((p) => prisma.product.create({ data: p })),
  );

  // eslint-disable-next-line no-console
  console.log('Seeding orders...');
  const ordersPlan: { status: OrderStatus; itemIdxs: number[]; quantities: number[] }[] = [
    { status: OrderStatus.PENDING, itemIdxs: [0, 4], quantities: [1, 2] },
    { status: OrderStatus.PENDING, itemIdxs: [5], quantities: [3] },
    { status: OrderStatus.PENDING, itemIdxs: [10, 11], quantities: [2, 4] },
    { status: OrderStatus.PENDING, itemIdxs: [13], quantities: [2] },
    { status: OrderStatus.PAID, itemIdxs: [1, 3], quantities: [1, 1] },
    { status: OrderStatus.PAID, itemIdxs: [6, 7], quantities: [2, 2] },
    { status: OrderStatus.PAID, itemIdxs: [2], quantities: [1] },
    { status: OrderStatus.PAID, itemIdxs: [14], quantities: [1] },
    { status: OrderStatus.PAID, itemIdxs: [4, 5], quantities: [1, 1] },
    { status: OrderStatus.PROCESSING, itemIdxs: [0, 9], quantities: [1, 2] },
    { status: OrderStatus.PROCESSING, itemIdxs: [15, 16], quantities: [1, 3] },
    { status: OrderStatus.PROCESSING, itemIdxs: [12], quantities: [4] },
    { status: OrderStatus.PROCESSING, itemIdxs: [18, 19], quantities: [10, 20] },
    { status: OrderStatus.SHIPPED, itemIdxs: [1], quantities: [1] },
    { status: OrderStatus.SHIPPED, itemIdxs: [3, 4], quantities: [1, 2] },
    { status: OrderStatus.SHIPPED, itemIdxs: [8], quantities: [1] },
    { status: OrderStatus.SHIPPED, itemIdxs: [17], quantities: [50] },
    { status: OrderStatus.DELIVERED, itemIdxs: [0], quantities: [1] },
    { status: OrderStatus.DELIVERED, itemIdxs: [2, 5], quantities: [2, 1] },
    { status: OrderStatus.DELIVERED, itemIdxs: [7, 11], quantities: [1, 4] },
    { status: OrderStatus.DELIVERED, itemIdxs: [14], quantities: [1] },
    { status: OrderStatus.DELIVERED, itemIdxs: [10, 13], quantities: [2, 1] },
    { status: OrderStatus.DELIVERED, itemIdxs: [4, 5, 11], quantities: [1, 1, 2] },
    { status: OrderStatus.CANCELLED, itemIdxs: [1], quantities: [1] },
    { status: OrderStatus.CANCELLED, itemIdxs: [15], quantities: [1] },
    { status: OrderStatus.CANCELLED, itemIdxs: [3, 4], quantities: [1, 1] },
  ];

  const flowFromStatus: Record<OrderStatus, OrderStatus[]> = {
    PENDING: [],
    PAID: [OrderStatus.PENDING],
    PROCESSING: [OrderStatus.PENDING, OrderStatus.PAID],
    SHIPPED: [OrderStatus.PENDING, OrderStatus.PAID, OrderStatus.PROCESSING],
    DELIVERED: [OrderStatus.PENDING, OrderStatus.PAID, OrderStatus.PROCESSING, OrderStatus.SHIPPED],
    CANCELLED: [OrderStatus.PENDING],
  };

  for (let i = 0; i < ordersPlan.length; i++) {
    const plan = ordersPlan[i]!;
    const customer = customers[i % customers.length]!;
    const author = i % 3 === 0 ? admin : operator;

    const items = plan.itemIdxs.map((idx, j) => {
      const product = products[idx]!;
      const quantity = plan.quantities[j]!;
      const unitPriceCents = product.priceCents;
      return {
        product,
        quantity,
        unitPriceCents,
        totalCents: unitPriceCents * quantity,
      };
    });

    const subtotalCents = items.reduce((sum, it) => sum + it.totalCents, 0);
    const discountCents = i % 7 === 0 ? Math.floor(subtotalCents * 0.05) : 0;
    const totalCents = subtotalCents - discountCents;

    const orderNumber = await reserveOrderNumber();

    const order = await prisma.order.create({
      data: {
        orderNumber,
        customerId: customer.id,
        status: plan.status,
        subtotalCents,
        discountCents,
        totalCents,
        createdById: author.id,
        items: {
          create: items.map((it) => ({
            productId: it.product.id,
            quantity: it.quantity,
            unitPriceCents: it.unitPriceCents,
            totalCents: it.totalCents,
          })),
        },
      },
    });

    const path = [...flowFromStatus[plan.status], plan.status];
    let prev: OrderStatus | null = null;
    for (const s of path) {
      await prisma.orderStatusHistory.create({
        data: {
          orderId: order.id,
          fromStatus: prev,
          toStatus: s,
          changedById: author.id,
          reason: prev === null ? null : `seed transition ${prev}->${s}`,
        },
      });
      prev = s;
    }
  }

  // eslint-disable-next-line no-console
  console.log('Seed completed.');
}

main()
  .catch((err) => {
    // eslint-disable-next-line no-console
    console.error(err);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
