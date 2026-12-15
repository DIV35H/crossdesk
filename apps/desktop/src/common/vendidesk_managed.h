/*
 * VendiDesk addition (not part of upstream CrossDesk). GPL-3.0-only, like the
 * rest of this application.
 *
 * Phase 4, step 8:
 *  - Enrolment: `VendiDesk.exe --enrol K7Q2-M9XD-4HTR` (run as administrator,
 *    usually by the silent installer) stores an enrolment code. The next time
 *    the machine host signs in to the VendiDesk server it sends the code once;
 *    the server puts this PC into the device library. The code is then
 *    deleted.
 *  - Managed devices: the server tells each device whether it is in the
 *    library. A device in the library switches off direct LAN access (which
 *    bypasses the server and its technician checks), and remembers this so it
 *    stays off even before it reaches the server.
 *
 * On Windows both files live in %ProgramData%\VendiDesk, which only
 * administrators and SYSTEM can change; the code file can be read only by
 * them. Other platforms keep the "managed" state in memory only and do not
 * support --enrol yet.
 */

#ifndef VENDIDESK_MANAGED_H_
#define VENDIDESK_MANAGED_H_

#include <optional>
#include <string>

namespace crossdesk::vendidesk {

// "k7q2 m9xd-4htr" -> "K7Q2M9XD4HTR"; empty if it cannot be a code.
std::string NormalizeEnrolCode(const std::string& text);

// Stores the code for the machine host to send (administrators only).
bool SavePendingEnrolCode(const std::string& code, std::string& error);
std::optional<std::string> PendingEnrolCode();
void ClearPendingEnrolCode();

// True if this device is in the VendiDesk device library.
bool IsManaged();

// False in VendiDesk builds: the app is only the PC being supported and
// never starts a remote-control session itself.
bool OutgoingConnectionsAllowed();
// From the server. Persists the state where this process may (best effort).
void SetManaged(bool managed);
// True once after the managed state changed (to re-apply LAN settings).
bool ConsumeManagedChange();

// The computer's name, for the library entry.
std::string ComputerName();

}  // namespace crossdesk::vendidesk

#endif  // VENDIDESK_MANAGED_H_
