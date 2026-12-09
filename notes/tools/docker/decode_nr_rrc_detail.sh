#!/bin/sh
# Show one Measurement Report and one RRC Reconfiguration in full, and which top-level
# items the Reconfigurations contain (what the network keeps changing).
F=${1:-/d/diag_capture_20261129.pcap}
mkdir -p /root/.local/lib/wireshark/plugins && cp $(find /opt/qcsuper -name '*.lua') /root/.local/lib/wireshark/plugins/
mr=$(tshark -r "$F" -Y 'nr-rrc.measurementReport_element' -T fields -e frame.number 2>/dev/null | head -1)
rc=$(tshark -r "$F" -Y 'nr-rrc.rrcReconfiguration_element' -T fields -e frame.number 2>/dev/null | head -1)
echo "== Measurement Report (frame $mr)"
tshark -r "$F" -Y "frame.number==$mr" -O nr-rrc 2>/dev/null | sed -n '/NR Radio Resource Control/,$p' | sed 's/^    //' | head -60
echo "== RRC Reconfiguration (frame $rc)"
tshark -r "$F" -Y "frame.number==$rc" -O nr-rrc 2>/dev/null | sed -n '/NR Radio Resource Control/,$p' | sed 's/^    //' | head -90
echo "== items present across all Reconfigurations"
tshark -r "$F" -Y 'nr-rrc.rrcReconfiguration_element' -O nr-rrc 2>/dev/null | grep -oE '(measConfig|measObjectToAddModList|reportConfigToAddModList|measIdToAddModList|measIdToRemoveList|reportConfigToRemoveList|sCellToAddModList|sCellToReleaseList|spCellConfig|reconfigurationWithSync|secondaryCellGroup|masterCellGroup|radioBearerConfig|ssb-ToMeasure|s-MeasureConfig|nonCriticalExtension|absoluteFrequencySSB|ssbFrequency|carrierFreq|physCellId|servCellIndex|sCellIndex)' | sort | uniq -c | sort -rn
echo "== ARFCNs / PCIs mentioned anywhere"
tshark -r "$F" -V 2>/dev/null | grep -oE '(ssbFrequency|absoluteFrequencySSB|carrierFreq|arfcn-ValueNR)[^,]*: [0-9]+|physCellId: [0-9]+|servCellId: [0-9]+' | sort | uniq -c | sort -rn | head -20
