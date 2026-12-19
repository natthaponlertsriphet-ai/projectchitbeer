/**
 * WORKTIME — Prisma MongoDB Database Seeder
 */

import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

async function main() {
  console.log('Seeding WORKTIME MongoDB database with Prisma...');

  // 1. Seed Working Settings
  const settings = [
    { settingKey: 'shift_start_time', settingValue: '09:00:00', description: 'เวลาเริ่มงานปกติ' },
    { settingKey: 'shift_end_time', settingValue: '18:00:00', description: 'เวลาเลิกงานปกติ' },
    { settingKey: 'grace_period_minutes', settingValue: '15', description: 'ระยะเวลาอนุโลมก่อนนับว่าสาย (นาที)' },
    { settingKey: 'require_wifi_strict', settingValue: '1', description: 'บังคับตรวจสอบ Wi-Fi บริษัท' }
  ];

  for (const s of settings) {
    await prisma.workingSetting.upsert({
      where: { settingKey: s.settingKey },
      update: {},
      create: s
    });
  }

  // 2. Seed Primary Authorized Wi-Fi Networks (from environment variables)
  const primarySsid = process.env.PRIMARY_WIFI_SSID || 'YOUR_CORP_WIFI';
  const primarySubnet = process.env.PRIMARY_WIFI_SUBNET || '192.168.1.0/24';
  const primaryGateway = process.env.PRIMARY_WIFI_GATEWAY || '192.168.1.1';
  const primaryBssid = process.env.PRIMARY_WIFI_BSSID || '00:00:00:00:00:00';
  const primaryLockedIp = process.env.PRIMARY_WIFI_IP || '192.168.1.100';

  const existingWifi = await prisma.wifiNetwork.findFirst({
    where: { ssid: primarySsid }
  });

  let wifi;
  if (existingWifi) {
    wifi = await prisma.wifiNetwork.update({
      where: { id: existingWifi.id },
      data: {
        ssid: primarySsid,
        ipSubnet: primarySubnet,
        gatewayIp: primaryGateway,
        bssidMac: primaryBssid,
        location: 'สำนักงานใหญ่ (จุดลงเวลาหลัก)',
        isActive: true,
        isPrimary: true,
        lockedIp: primaryLockedIp
      }
    });
  } else {
    wifi = await prisma.wifiNetwork.create({
      data: {
        ssid: primarySsid,
        ipSubnet: primarySubnet,
        gatewayIp: primaryGateway,
        bssidMac: primaryBssid,
        location: 'สำนักงานใหญ่ (จุดลงเวลาหลัก)',
        isActive: true,
        isPrimary: true,
        lockedIp: primaryLockedIp
      }
    });
  }

  console.log(`✓ Seeded Wi-Fi Network: ${wifi.ssid}`);

  // 3. Seed Departments
  const engDept = await prisma.department.upsert({
    where: { deptCode: 'DEP-ENG' },
    update: {},
    create: {
      deptCode: 'DEP-ENG',
      nameTh: 'วิศวกรรมซอฟต์แวร์',
      nameEn: 'Software Engineering',
      description: 'ฝ่ายพัฒนาซอฟต์แวร์และโครงสร้างพื้นฐานไอที'
    }
  });

  console.log(`✓ Seeded Department: ${engDept.nameTh}`);

  // 4. Seed Superadmin User
  await prisma.user.upsert({
    where: { username: 'admin' },
    update: {},
    create: {
      username: 'admin',
      passwordHash: '$2y$10$e8w8/Q0O..DemoHashPlaceholderForProduction..AdminWT2026',
      role: 'admin'
    }
  });

  console.log(`✓ Seeded Admin User: admin`);
  console.log('Seeding MongoDB completed successfully (Employee database ready for custom input)!');
}

main()
  .catch((e) => {
    console.error('Error seeding with Prisma:', e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
