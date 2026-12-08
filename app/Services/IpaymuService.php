<?php

namespace App\Services;

use App\Models\Invoice;
use App\Support\SettingsStore;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use RuntimeException;

/**
 * Minimal iPaymu API v2 client for subscription payments.
 *
 * Docs: https://docs.ipaymu.com (Redirect Payment, Signature, Callback).
 *
 * Konfigurasi dibaca dari tabel `settings` (key: ipaymu_va, ipaymu_api_key,
 * ipaymu_sandbox, ipaymu_base_url), lalu dari config/services.php (.env).
 * Ini memungkinkan Super Admin mengkonfigurasi lewat halaman Settings tanpa
 * perlu redeploy.
 */
class IpaymuService
{
    protected ?string $va = null;

    protected ?string $apiKey = null;

    protected ?bool $sandbox = null;

    protected ?string $baseUrl = null;

    protected bool $loaded = false;

    protected function loadConfig(): void
    {
        if ($this->loaded) {
            return;
        }

        $svc = config('services.ipaymu', []);

        $va = SettingsStore::get('ipaymu_va');
        $apiKey = SettingsStore::get('ipaymu_api_key');
        $sandbox = SettingsStore::get('ipaymu_sandbox');
        $baseUrl = SettingsStore::get('ipaymu_base_url');

        $this->va = filled($va) ? (string) $va : (string) ($svc['va'] ?? '');
        $this->apiKey = filled($apiKey) ? (string) $apiKey : (string) ($svc['api_key'] ?? '');
        $this->sandbox = filled($sandbox)
            ? filter_var($sandbox, FILTER_VALIDATE_BOOLEAN)
            : filter_var($svc['sandbox'] ?? true, FILTER_VALIDATE_BOOLEAN);
        $this->baseUrl = filled($baseUrl) ? (string) $baseUrl : (filled($svc['base_url'] ?? null) ? (string) $svc['base_url'] : null);

        $this->loaded = true;
    }

    /**
     * Cek apakah gateway sudah dikonfigurasi dengan lengkap.
     */
    public function isConfigured(): bool
    {
        $this->loadConfig();

        return $this->va !== '' && $this->apiKey !== '';
    }

    /**
     * Buat invoice + tautan pembayaran iPaymu.
     *
     * @return array{url: string, reference: string, raw: array}
     */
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

    /**
     * Cek status transaksi (authoritative confirmation).
     */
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

    /**
     * Signature callback = HMAC-SHA256(json(ksort(payload)), VA).
     */
    public function verifyCallbackSignature(array $payload, ?string $signature): bool
    {
        $this->loadConfig();

        if ($this->va === '' || blank($signature)) {
            return false;
        }

        unset($payload['signature']);
        ksort($payload);

        $expected = hash_hmac('sha256', json_encode($payload), $this->va);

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

    /**
     * POST ke endpoint iPaymu.
     */
    protected function post(string $path, array $body): array
    {
        $this->loadConfig();

        $va = (string) $this->va;
        $apiKey = (string) $this->apiKey;
        $jsonBody = json_encode($body, JSON_UNESCAPED_SLASHES);
        $hash = strtolower(hash('sha256', $jsonBody));
        $stringToSign = 'POST:'.$va.':'.$hash.':'.$apiKey;
        $signature = hash_hmac('sha256', $stringToSign, $apiKey);

        $response = Http::withHeaders([
            'Accept' => 'application/json',
            'Content-Type' => 'application/json',
            'va' => $va,
            'signature' => $signature,
            'timestamp' => now()->format('YmdHis'),
        ])->withBody($jsonBody, 'application/json')->post($this->baseUrl().$path);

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
        if (filled($this->baseUrl)) {
            return rtrim((string) $this->baseUrl, '/');
        }

        return $this->sandbox
            ? 'https://sandbox.ipaymu.com/api/v2'
            : 'https://my.ipaymu.com/api/v2';
    }
}
