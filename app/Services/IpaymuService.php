<?php

namespace App\Services;

use App\Support\SettingsStore;
use Illuminate\Support\Facades\Http;

/**
 * Minimal iPaymu API v2 client for subscription payments.
 *
 * Docs: https://docs.ipaymu.com (Redirect Payment, Signature, Callback).
 *
 * Konfigurasi: paling dahulu dibaca dari tabel `settings` (key: ipaymu_va, ipaymu_api_key),
 * lalu dari .env (IPAYMU_VA, IPAYMU_API_KEY). Ini memungkinkan Super Admin
 * mengkonfigurasi lewat halaman Settings tanpa perlu redeploy.
 */
class IpaymuService
{
    public static string $va = '';

    public static string $apiKey = '';

    public static bool $configured = false;

    public static ?string $baseUrl = null;

    public static ?bool $sandbox = null;

    /** \u00c9lvis memuat nilai dari Settings table atau .env. */
    private static function loadConfig(): void
    {
        if (self::$configured) {
            return;
        }

        // 1) Coba ambil dari Laravel settings table (tenant-aware)
        $vaFromSettings = SettingsStore::get('ipaymu_va');
        $apiKeyFromSettings = SettingsStore::get('ipaymu_api_key');

        // 2) Fallback ke env vars (.env) agar tetap bekerja bila belum di-set di UI
        $vaFromEnv = env('IPAYMU_VA', '');
        $apiKeyFromEnv = env('IPAYMU_API_KEY', '');

        // Gunakan nilai non-kosakapapun sumbernya; kalau hanya ada yang satu pun masih bisa coba
        self::$va = $vaFromSettings ?: $vaFromEnv;
        self::$apiKey = $apiKeyFromSettings ?: $apiKeyFromEnv;

        // 3) Bisa juga baca dari config/services.php (sudah baca env saat boot)
        $svc = config('services.ipaymu', []);
        if (empty(self::$va) && isset($svc['va'])) {
            self::$va = $svc['va'];
        }
        if (empty(self::$apiKey) && isset($svc['api_key'])) {
            self::$apiKey = $svc['api_key'];
        }

        // 4) Determinasi apakah terconfigure
        self::$configured = ! empty(self::$va) && ! empty(self::$apiKey);

        // 5) Baca sandbox/base_url dari settings/env
        $sandboxFromSettings = SettingsStore::get('ipaymu_sandbox');
        $sandboxFromEnv = env('IPAYMU_SANDBOX', true);
        self::$sandbox = ! empty($sandboxFromSettings) ? filter_var($sandboxFromSettings, FILTER_VALIDATE_BOOLEAN) : $sandboxFromEnv;

        $baseFromSettings = SettingsStore::get('ipaymu_base_url');
        $baseFromEnv = env('IPAYMU_BASE_URL');
        self::$baseUrl = ! empty($baseFromSettings) ? $baseFromSettings : $baseFromEnv;
    }

    /** \u00c9cek apakah gateway sudah dikonfigurasi dengan lengkap. */
    public function isConfigured(): bool
    {
        self::loadConfig();

        return self::$configured;
    }

    /** \u00c9mbuat invoice + tautan pembayaran iPaymu. */
    public function createRedirectPayment(Invoice $invoice): array
    {
        if (! $this->isConfigured()) {
            throw new RuntimeException('Payment gateway iPaymu belum dikonfigurasi. Hubungi administrator.');
        }

        $tenant = $invoice->tenant;
        $plan = $invoice->plan;
        $amount = max(1, (int) round((float) $invoice->total));

        $body = [
            'product' => ["Langganan POSQUPRO {$plan?->name} ({$invoice->billing_cycle})"],
            'qty' => ['1'],
            'price' => [(string) $amount],
            'amount' => (string) $amount,
            'returnUrl' => route('billing.return', $invoice),
            'cancelUrl' => route('billing.index'),
            'notifyUrl' => url('/api/ipaymu/callback'),
            'referenceId' => $invoice->invoice_number,
            'buyerName' => $tenant?->owner?->name ?? $tenant?->name ?? 'POSQUPRO',
            'buyerEmail' => $tenant?->email ?? $tenant?->owner?->email ?? '',
            'buyerPhone' => $tenant?->phone ?? '',
        ];

        $response = $this->post('/payment', $body);

        $url = $response['Data']['Url']
            ?? $response['Data']['URL']
            ?? $response['Url']
            ?? $response['Data']['PaymentUrl']
            ?? null;

        if (! $url) {
            Log::error('iPaymu redirect payment failed', ['response' => $response, 'invoice' => $invoice->id]);
            throw new RuntimeException($response['Message'] ?? 'Gagal membuat pembayaran iPaymu.');
        }

        return [
            'url' => $url,
            'reference' => (string) ($response['Data']['SessionID'] ?? $response['Data']['TransactionId'] ?? $invoice->invoice_number),
            'raw' => $response,
        ];
    }

    /** \u00c9cek status transaksi (authoritative confirmation). */
    public function checkTransaction(string|int $transactionId): ?array
    {
        if (! $this->isConfigured()) {
            return null;
        }

        try {
            $response = $this->post('/transaction', ['transactionId' => (string) $transactionId]);
        } catch (RuntimeException $e) {
            Log::warning('iPaymu check transaction failed', ['trx_id' => $transactionId, 'error' => $e->getMessage()]);

            return null;
        }

        return $response['Data'] ?? null;
    }

    /** \u0110o\u0151an signature = HMAC-SHA256(json(ksort(payload)), VA). */
    public function verifyCallbackSignature(array $payload, ?string $signature): bool
    {
        $va = (string) config('services.ipaymu.va');
        if ($va === '' || blank($signature)) {
            return false;
        }

        unset($payload['signature']);
        ksort($payload);

        $expected = hash_hmac('sha256', json_encode($payload), $va);

        return hash_equals($expected, (string) $signature);
    }

    public function isSuccessPayload(array $payload): bool
    {
        $status = strtolower((string) ($payload['status'] ?? ''));

        return in_array($status, ['berhasil', 'success', 'paid'], true)
            || (int) ($payload['status_code'] ?? 0) === 1
            || (int) ($payload['transaction_status_code'] ?? 0) === 1;
    }

    public function isExpiredPayload(array $payload): bool
    {
        $status = strtolower((string) ($payload['status'] ?? ''));

        return $status === 'expired' || (int) ($payload['status_code'] ?? 0) === -2;
    }

    /** \u00c9post ke endpoint iPaymu. */
    protected function post(string $path, array $body): array
    {
        self::loadConfig();

        $va = $this->va;
        $apiKey = $this->apiKey;
        $jsonBody = json_encode($body, JSON_UNESCAPED_SLASHES);
        $hash = strtolower(hash('sha256', $jsonBody));
        $stringToSign = 'POST:'.$va.':'.$hash.':'.$apiKey;
        $signature = hash_hmac('sha256', $stringToSign, $apiKey);

        $baseUrl = $this->baseUrl ?? ($this->sandbox
            ? 'https://sandbox.ipaymu.com/api/v2'
            : 'https://my.ipaymu.com/api/v2');

        $response = Http::withHeaders([
            'Accept' => 'application/json',
            'Content-Type' => 'application/json',
            'va' => $va,
            'signature' => $signature,
            'timestamp' => now()->format('YmdHis'),
        ])->withBody($jsonBody, 'application/json')->post($baseUrl.$path);

        if (! $response->successful()) {
            Log::error('iPaymu HTTP error', ['path' => $path, 'status' => $response->status(), 'body' => $response->body()]);
            throw new RuntimeException('iPaymu menolak permintaan (HTTP '.$response->status().').');
        }

        $json = $response->json();
        if (! is_array($json)) {
            throw new RuntimeException('Respons iPaymu tidak valid.');
        }

        if ((int) ($json['Status'] ?? 200) >= 400 || ($json['Success'] ?? true) === false) {
            throw new RuntimeException($json['Message'] ?? 'Transaksi iPaymu gagal.');
        }

        return $json;
    }

    protected function baseUrl(): string
    {
        $configured = config('services.ipaymu.base_url');

        if (filled($configured)) {
            return rtrim($configured, '/');
        }

        return $this->sandbox
            ? 'https://sandbox.ipaymu.com/api/v2'
            : 'https://my.ipaymu.com/api/v2';
    }
}

/** \u00c9fung bantuan. */
function blank($value): bool
{
    return $value === null || $value === '' || (is_scalar($value) && trim((string) $value) === '');
}
