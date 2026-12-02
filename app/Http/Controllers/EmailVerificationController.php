<?php

namespace App\Http\Controllers;

use App\Models\User;
use Illuminate\Auth\Events\Verified;
use Illuminate\Http\Request;
use Inertia\Inertia;

/**
 * Email verification for self-service signups (website + mobile).
 *
 * The signed link intentionally does not require a login session so it can be
 * opened from any browser, including the mail app on the customer's phone.
 */
class EmailVerificationController extends Controller
{
    public function notice(Request $request)
    {
        if ($request->user()->hasVerifiedEmail()) {
            return redirect('/dashboard');
        }

        return Inertia::render('Auth/VerifyEmail', [
            'email' => $request->user()->email,
        ]);
    }

    public function send(Request $request)
    {
        if ($request->user()->hasVerifiedEmail()) {
            return redirect('/dashboard');
        }

        $request->user()->sendEmailVerificationNotification();

        return back()->with('success', 'Tautan verifikasi telah dikirim ulang ke '.$request->user()->email.'.');
    }

    public function verify(Request $request, int $id, string $hash)
    {
        $user = User::find($id);

        if (! $user || ! hash_equals(sha1($user->email), $hash)) {
            abort(403, 'Tautan verifikasi tidak valid.');
        }

        if (! $user->hasVerifiedEmail()) {
            $user->markEmailAsVerified();
            event(new Verified($user));
        }

        if (auth()->check() && auth()->id() === $user->id) {
            return redirect('/dashboard?verified=1')->with('success', 'Email berhasil diverifikasi.');
        }

        return redirect('/login?verified=1')->with('success', 'Email berhasil diverifikasi. Silakan masuk.');
    }
}
