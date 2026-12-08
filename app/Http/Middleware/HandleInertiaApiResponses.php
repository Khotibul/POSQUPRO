<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Auth\Access\AuthorizationException;
use Illuminate\Auth\AuthenticationException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Exception\HttpExceptionInterface;

/**
 * Halaman web memakai Inertia `router.post/put/delete` untuk memanggil rute
 * `/api/v1/*` yang mengembalikan JSON. Inertia menolak respons JSON mentah,
 * sehingga request browser diterjemahkan menjadi redirect biasa (dengan
 * flash message / validation errors). Request non-Inertia (mobile, API token)
 * dibiarkan apa adanya.
 */
class HandleInertiaApiResponses
{
    public function handle(Request $request, Closure $next): Response
    {
        if (! $request->header('X-Inertia')) {
            return $next($request);
        }

        try {
            $response = $next($request);
        } catch (ValidationException $e) {
            return back()->withInput()->withErrors($e->errors());
        } catch (AuthenticationException $e) {
            return back()->with('error', 'Sesi Anda telah berakhir. Silakan masuk kembali.');
        } catch (AuthorizationException $e) {
            return back()->with('error', $e->getMessage() ?: 'Anda tidak memiliki akses untuk aksi ini.');
        } catch (HttpExceptionInterface $e) {
            return back()->with('error', $e->getMessage() ?: 'Terjadi kesalahan pada server.');
        }

        if (! $response instanceof JsonResponse) {
            return $response;
        }

        $data = $response->getData(true);

        if ($response->getStatusCode() >= 400) {
            $errors = is_array($data['errors'] ?? null) ? $data['errors'] : [];

            return back()
                ->withInput()
                ->withErrors($errors)
                ->with('error', $data['message'] ?? 'Terjadi kesalahan saat menyimpan data.');
        }

        return back();
    }
}
