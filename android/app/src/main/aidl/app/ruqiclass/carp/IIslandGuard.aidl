package app.ruqiclass.carp;
import android.os.Bundle;
import android.os.IBinder;

// Deliberately no arbitrary package, UID, shell command or firewall chain.
interface IIslandGuard {
    Bundle inspect() = 0;
    Bundle prepare(String nonce, IBinder owner) = 1;
    Bundle begin(String nonce) = 2;
    Bundle finish(String nonce) = 3;
    void destroy() = 16777114;
}
