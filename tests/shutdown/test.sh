#!/bin/bash
# vim: dict+=/usr/share/beakerlib/dictionary.vim cpt=.,w,b,u,t,i,k
. /usr/share/beakerlib/beakerlib.sh || exit 1
. ../dnsconfd_helper_functions.sh || exit 1

# Time in seconds that the helper unit takes to stop. dnsconfd is not stopped
# until this unit is, while unbound is stopped right at the start of shutdown.
SLOW_STOP_DELAY=3
# Maximum acceptable time in seconds for the whole shutdown. A healthy one
# takes little more than SLOW_STOP_DELAY; the pre-fix hang was 45s on top.
SHUTDOWN_TIMEOUT=20

rlJournalStart
    rlPhaseStartSetup
        rlRun "tmp=\$(mktemp -d)" 0 "Create tmp directory"
        rlRun "pushd $tmp"
        rlRun "set -o pipefail"
        # the journal has to outlive the container so we can examine the shutdown
        rlRun "mkdir journal"
        rlRun "dnsconfd_cid=\$(podman run --privileged -d --dns='none' -v $tmp/journal:/var/log/journal:Z dnsconfd_testing:latest)" 0 "Starting dnsconfd container"
    rlPhaseEnd

    rlPhaseStartTest "dnsconfd stops promptly when unbound is stopped first"
        rlRun "poll_cmd 30 'podman exec $dnsconfd_cid dnsconfd status --json | jq -e \".state == \\\"RUNNING\\\"\"'" \
            0 "Waiting for dnsconfd to be running"
        rlRun "podman exec $dnsconfd_cid systemctl is-active unbound" 0 "unbound is running"
        rlRun "podman exec $dnsconfd_cid sh -c 'printf \"[Unit]\nAfter=dnsconfd.service\n[Service]\nType=oneshot\nRemainAfterExit=yes\nExecStart=/bin/true\nExecStop=/bin/sleep $SLOW_STOP_DELAY\n\" > /run/systemd/system/slow-stop.service'" \
            0 "Creating unit that delays stop of dnsconfd"
        rlRun "podman exec $dnsconfd_cid systemctl daemon-reload"
        rlRun "podman exec $dnsconfd_cid systemctl start slow-stop.service"
        START_TIME=$(date +%s)
        rlRun "podman exec $dnsconfd_cid systemctl poweroff" 0 "Shutting the system down"
        rlRun "timeout 120 podman wait $dnsconfd_cid" 0 "Waiting for shutdown to finish"
        END_TIME=$(date +%s)
        ELAPSED=$((END_TIME - START_TIME))
        rlLog "Shutdown completed in ${ELAPSED}s"
        rlAssertGreater "shutdown must finish within ${SHUTDOWN_TIMEOUT}s" $SHUTDOWN_TIMEOUT $ELAPSED
        rlRun "journalctl -D journal --no-pager -u dnsconfd > dnsconfd.log" 0 "Getting dnsconfd logs"
        # make sure that the scenario we want to test really happened
        rlAssertGrep "Cache stopped" dnsconfd.log
        rlAssertGrep "Stopped dnsconfd.service" dnsconfd.log
        rlAssertNotGrep "timed out" dnsconfd.log
        rlAssertNotGrep "SIGABRT" dnsconfd.log
        rlAssertNotGrep "Failed with result" dnsconfd.log
    rlPhaseEnd

    rlPhaseStartCleanup
        rlRun "journalctl -D journal --no-pager -u dnsconfd" 0 "Saving dnsconfd logs"
        rlRun "journalctl -D journal --no-pager -u unbound" 0 "Saving unbound logs"
        rlRun "journalctl -D journal --no-pager -u dnsconfd-unbound-control.path -u dnsconfd-unbound-control.service" 0 "Saving control unit logs"
        rlRun "popd"
        rlRun "podman stop -t 0 $dnsconfd_cid" 0 "Stopping containers"
        rlRun "podman container rm $dnsconfd_cid" 0 "Removing containers"
        rlRun "rm -r $tmp" 0 "Remove tmp directory"
    rlPhaseEnd
rlJournalEnd
