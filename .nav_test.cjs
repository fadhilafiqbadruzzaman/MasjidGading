const { chromium } = require('playwright');
(async () => {
  const browser = await chromium.launch({ headless: true });
  const page = await browser.newPage();
  await page.goto('http://localhost:8088/login.php');
  await page.fill('input[name=email]', 'superadmin@masjid-bgc.com');
  await page.fill('input[name=password]', 'password');
  await Promise.all([page.waitForNavigation(), page.click('button[type=submit]')]);
  console.log('AFTER_LOGIN=' + page.url());
  await page.goto('http://localhost:8088/panel.php?tab=events');
  await page.getByRole('link', { name: 'Pendaftar' }).first().click();
  await page.waitForTimeout(500);
  console.log('AFTER_PENDAFTAR=' + page.url());
  console.log('HAS_HEADER=' + await page.getByText(/Daftar Pendaftar Kegiatan/).count());
  await page.getByRole('link', { name: 'Kampanye Donasi' }).first().click();
  await page.waitForTimeout(300);
  console.log('AFTER_MENU=' + page.url());
  await browser.close();
})().catch(error => { console.error(error); process.exit(1); });
