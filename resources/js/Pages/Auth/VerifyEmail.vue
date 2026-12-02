<script setup>
import { computed } from 'vue'
import { useForm, usePage, router } from '@inertiajs/vue3'

defineProps({
  email: { type: String, required: true },
})

const page = usePage()
const flash = computed(() => page.props.flash || {})

const resend = useForm({})
function sendVerification() {
  resend.post('/email/verification-notification', { preserveScroll: true })
}

function logout() {
  router.post('/logout')
}
</script>
<template>
  <div class="min-h-screen flex items-center justify-center bg-background p-4">
    <div class="bg-card border border-border p-6 sm:p-8 rounded-xl shadow-lg w-full max-w-md">
      <div class="flex justify-center mb-4">
        <div class="rounded-2xl bg-purple-700 px-5 py-3">
          <img src="/logo.png" alt="POSQUPRO" class="h-10 sm:h-12 w-auto object-contain" />
        </div>
      </div>
      <p class="text-center text-muted-foreground text-sm mb-6 font-medium">SIMPLE • SMART • SUCCESS</p>

      <div class="flex justify-center mb-4">
        <div class="w-12 h-12 rounded-full bg-purple-100 flex items-center justify-center">
          <svg class="w-6 h-6 text-purple-700" fill="none" stroke="currentColor" viewBox="0 0 24 24">
            <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2"
              d="M3 8l7.89 5.26a2 2 0 002.22 0L21 8M5 19h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v10a2 2 0 002 2z" />
          </svg>
        </div>
      </div>

      <h1 class="text-center text-xl font-bold mb-2">Verifikasi Email Anda</h1>
      <p class="text-center text-muted-foreground text-sm mb-2">
        Kami telah mengirim tautan verifikasi ke
      </p>
      <p class="text-center text-sm font-semibold mb-6 break-all">{{ email }}</p>
      <p class="text-center text-muted-foreground text-sm mb-6">
        Klik tautan di email tersebut untuk mengaktifkan akun Anda. Setelah terverifikasi,
        Anda otomatis diarahkan ke dashboard.
      </p>

      <div v-if="flash.success" class="mb-4 p-3 bg-green-50 dark:bg-green-950 border border-green-200 dark:border-green-800 text-green-700 dark:text-green-300 text-sm rounded-lg">
        {{ flash.success }}
      </div>
      <div v-if="flash.error" class="mb-4 p-3 bg-red-50 dark:bg-red-950 border border-red-200 dark:border-red-800 text-red-700 dark:text-red-300 text-sm rounded-lg">
        {{ flash.error }}
      </div>

      <button :disabled="resend.processing" @click="sendVerification"
        class="w-full bg-primary text-primary-foreground py-2.5 rounded-lg text-sm font-medium hover:bg-primary/90 disabled:opacity-50 transition-colors">
        {{ resend.processing ? 'Mengirim...' : 'Kirim Ulang Email Verifikasi' }}
      </button>

      <p class="text-center text-sm text-muted-foreground mt-6">
        Salah alamat email?
        <button @click="logout" class="text-primary hover:underline font-medium">Keluar dan daftar ulang</button>
      </p>
    </div>
  </div>
</template>
