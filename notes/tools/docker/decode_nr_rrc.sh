#!/bin/sh
# Decode QCSuper 5G NR RRC frames (UDP 47928) with QCSuper's own Wireshark Lua plugin.
F=${1:-/d/diag_capture_20261129.pcap}
L=$(find /opt/qcsuper -name '*.lua' | head -5)
echo "Lua plugin(s): $L"
mkdir -p /root/.local/lib/wireshark/plugins && cp $L /root/.local/lib/wireshark/plugins/ 2>/dev/null
echo "== message summary"
tshark -r "$F" -T fields -e frame.number -e frame.time_relative -e _ws.col.Protocol -e _ws.col.Info 2>/dev/null > /tmp/sum.txt
cut -f3,4 /tmp/sum.txt | sed 's/[0-9]\{5,\}/N/g' | sort | uniq -c | sort -rn | head -30
echo "== first 12 messages"; head -12 /tmp/sum.txt
echo "== key fields (cell, PCI, ARFCN, bands, SIB contents)"
tshark -r "$F" -V 2>/dev/null | grep -iE 'physCellId|absoluteFrequencySSB|absoluteFrequencyPointA|freqBandIndicatorNR|carrierBandwidth|subcarrierSpacing|cellIdentity|trackingAreaCode|plmn-Identity|mcc|mnc|ssb-PeriodicityServingCell|q-RxLevMin|cellReservedForOperatorUse|ims-EmergencySupport|rrc|measResult|rsrp|rsrq|sinr|servCellIndex|dl-BWP|ul-BWP|maxMIMO|nrofHARQ|tdd-UL-DL|dl-UL-TransmissionPeriodicity|nrofDownlinkSlots|nrofUplinkSlots' | sed 's/^ *//' | sort | uniq -c | sort -rn | head -60
