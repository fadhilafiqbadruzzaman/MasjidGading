const { test, expect } = require('@playwright/test');

test('login and navigate all panel links', async ({ page }) => {
  await page.goto('http://localhost:8088/login.php');
  await page.fill('input[name="email"]', 'superadmin@masjid-bgc.com');
  await page.fill('input[name="password"]', 'password');
  await Promise.all([page.waitForNavigation(), page.click('button[type="submit"]')]);

  const tabs = ['Warta Masjid', 'Kegiatan', 'Kampanye Donasi', 'Program Bansos', 'Pengajuan Sosial', 'Qurban', 'Zakat & Penyaluran', 'Keuangan Kas', 'Tugas Pemeliharaan', 'Laporan Fasilitas', 'Pengguna & Role', 'Activity Log', 'Dashboard'];
  for (const tab of tabs) {
    await page.goto('http://localhost:8088/panel.php');
    await page.getByRole('link', { name: tab }).first().click();
    await expect(page).not.toHaveURL(/login\.php/);
    console.log(tab + ' => ' + page.url());
  }

  await page.goto('http://localhost:8088/panel.php?tab=events');
  await page.getByRole('link', { name: 'Pendaftar' }).first().click();
  await expect(page).toHaveURL(/participants=/);
  await expect(page.getByText(/Daftar Pendaftar Kegiatan/)).toBeVisible();
  console.log('Pendaftar => ' + page.url());
});
