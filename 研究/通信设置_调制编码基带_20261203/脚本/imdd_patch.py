"""Thread OFDM baseband parameters through uwld_imdd_waveform: format from the optional 7th argument,
DC bias from the format (default 3, unchanged arithmetic), info.ofdm_bias_sigma reports the value used."""
from pathlib import Path
p = Path(r"E:/UWLD/uwld_imdd_waveform.m")
s = p.read_bytes().decode("utf-8")
reps = [
("function [llr,info] = uwld_imdd_waveform(bits,mode,fs,taps_w,receiver,stream)\n",
 "function [llr,info] = uwld_imdd_waveform(bits,mode,fs,taps_w,receiver,stream,ofdm)\n"),
("% Formats come from uwld_modem_format: OOK and M-PAM (Gray), M-PPM, DCO-OFDM with 4/16-QAM.\n",
 "% Formats come from uwld_modem_format: OOK and M-PAM (Gray), M-PPM, DCO-OFDM with 4/16-QAM.\n"
 "% ofdm (optional): DCO-OFDM fft points, cyclic prefix and DC bias (see uwld_modem_format); default 64/16/3.\n"),
("    stream (1,1) RandStream\nend\n",
 "    stream (1,1) RandStream\n    ofdm = []\nend\n"),
("format = uwld_modem_format(mode);\n", "format = uwld_modem_format(mode,ofdm);\n"),
("        scale = N/(3*sqrt(2*D));\n", "        scale = N/(format.ofdm_bias_sigma*sqrt(2*D));\n"),
("        info.ofdm_data_tones = D; info.ofdm_bias_sigma = 3;\n",
 "        info.ofdm_data_tones = D; info.ofdm_bias_sigma = format.ofdm_bias_sigma;\n"),
]
for old, new in reps:
    assert s.count(old) == 1, old
    s = s.replace(old, new)
p.write_bytes(s.encode("utf-8"))
print("patched", p.name)
