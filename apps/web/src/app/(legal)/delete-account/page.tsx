import type { Metadata } from 'next'
import { DeleteAccountView } from '@/components/legal/delete-account-view'

export const metadata: Metadata = { title: 'Hisobni o‘chirish' }

/** The stores' required page: how to delete a Lookly account, with or without the app. */
export default function DeleteAccountPage() {
  return <DeleteAccountView />
}
