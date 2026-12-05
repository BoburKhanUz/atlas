import type { Metadata } from 'next'
import { SettingsPage } from '@/components/admin/settings-page'

export const metadata: Metadata = { title: 'Tizim sozlamalari' }

export default function AdminSettingsRoute() {
  return <SettingsPage />
}
