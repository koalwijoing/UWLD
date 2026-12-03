"""Wire the case's modulation, coding and OFDM baseband settings into the two modem replay pages.
uwld_receiver_replay.m: initial modulation/coding from the case (kept while the same case stays loaded),
OFDM parameters from the case, baseband line in the result tooltip.
uwld_research_panel.m: same initial values; baseband line in the status tooltip.
Every search string must occur exactly once, otherwise nothing is written."""
from pathlib import Path

BS = chr(92)  # backslash, kept out of the literals below

def patch(path, reps):
    p = Path(path)
    s = p.read_bytes().decode("utf-8")
    for old, new in reps:
        old = old.replace("<BS>", BS)
        new = new.replace("<BS>", BS)
        assert s.count(old) == 1, (path, old[:90])
        s = s.replace(old, new)
    p.write_bytes(s.encode("utf-8"))
    print("patched", p.name)

patch(r"E:/UWLD/uwld_receiver_replay.m", [
("modemCaseRate = NaN;\n",
 "modemCaseRate = NaN;\nmodemCaseLink = \"\";\ncaseLink = uwld_link_settings();\n"),
("    'Tag','uwld_replay_modem_modulation','ValueChangedFcn',@(~,~) update_modem(), ...\n"
 "    'Tooltip','各方式平均发射光功率相同，等于“1”电平功率的一半。');\n",
 "    'Tag','uwld_replay_modem_modulation','ValueChangedFcn',@(~,~) update_modem(), ...\n"
 "    'Tooltip',['初值取自「仿真设置 → 通信与噪声」。各方式平均发射光功率相同，' ...\n"
 "    '等于“1”电平功率的一半；DCO-OFDM 的点数、循环前缀和偏置取自案例。']);\n"),
("    'ValueChangedFcn',@(~,~) update_modem(), ...\n"
 "    'Tooltip','RS 为硬判决代数译码；Turbo 与 LDPC 为软判决迭代译码。');\n",
 "    'ValueChangedFcn',@(~,~) update_modem(), ...\n"
 "    'Tooltip','初值取自「仿真设置 → 通信与噪声」。RS 为硬判决代数译码；Turbo 与 LDPC 为软判决迭代译码。');\n"),
("                newReceiver = uwld_receiver_settings();\n",
 "                newReceiver = uwld_receiver_settings();\n                newLink = uwld_link_settings();\n"),
("                newReceiver = uwld_receiver_settings(run.parameters);\n",
 "                newReceiver = uwld_receiver_settings(run.parameters);\n"
 "                newLink = uwld_link_settings(run.parameters);\n"),
("            if caseRate~=modemCaseRate\n"
 "                modemRate.Value = caseRate/1e6;\n"
 "                modemCaseRate = caseRate;\n"
 "            end\n",
 "            if caseRate~=modemCaseRate\n"
 "                modemRate.Value = caseRate/1e6;\n"
 "                modemCaseRate = caseRate;\n"
 "            end\n"
 "            % 调制与编码的初值取自案例；同一案例内在本页的改动保留。\n"
 "            caseLink = newLink;\n"
 "            linkKey = caseLink.modulation+\"|\"+caseLink.fec;\n"
 "            if linkKey~=modemCaseLink\n"
 "                modemMode.Value = char(caseLink.modulation);\n"
 "                modemFec.Value = char(caseLink.fec);\n"
 "                modemCaseLink = linkKey;\n"
 "            end\n"),
("                    settings.rate_bps,settings.blocks,ScatterDelay=delay, ...\n"
 "                    Progress=@(x) modem_progress(share(1)*x));\n",
 "                    settings.rate_bps,settings.blocks,ScatterDelay=delay,Ofdm=caseLink.ofdm, ...\n"
 "                    Progress=@(x) modem_progress(share(1)*x));\n"),
("                    ScatterDelay=delay,Progress=@(x) modem_progress(share(1)+share(2)*x));\n",
 "                    ScatterDelay=delay,Ofdm=caseLink.ofdm, ...\n"
 "                    Progress=@(x) modem_progress(share(1)+share(2)*x));\n"),
("        modemStatus.Tooltip = sprintf('%s<BS>n%s<BS>n通信种子 %u（671281 + 波动种子）',detail,o.scope,x.seed);\n",
 "        if strlength(o.baseband)>0, detail = sprintf('%s<BS>n%s',detail,o.baseband); end\n"
 "        modemStatus.Tooltip = sprintf('%s<BS>n%s<BS>n通信种子 %u（671281 + 波动种子）',detail,o.scope,x.seed);\n"),
])

patch(r"E:/UWLD/uwld_research_panel.m", [
("refresh = @refresh_case;\nprevious_case_rate = NaN;\n",
 "refresh = @refresh_case;\nprevious_case_rate = NaN;\nprevious_case_link = \"\";\n"),
("    'Tooltip','各方式平均发射光功率相同。DCO-OFDM 用直流偏置形成可发射的非负光强。');\n",
 "    'Tooltip',['初值取自「仿真设置 → 通信与噪声」。各方式平均发射光功率相同。' ...\n"
 "    'DCO-OFDM 用直流偏置形成可发射的非负光强，点数、循环前缀和偏置取自案例。']);\n"),
("    'ItemsData',{'None','RS','Turbo','LDPC'},'Tag','uwld_modem_fec', ...\n"
 "    'Tooltip','RS 为硬判决代数译码；Turbo 与 LDPC 为软判决迭代译码。');\n",
 "    'ItemsData',{'None','RS','Turbo','LDPC'},'Tag','uwld_modem_fec', ...\n"
 "    'Tooltip','初值取自「仿真设置 → 通信与噪声」。RS 为硬判决代数译码；Turbo 与 LDPC 为软判决迭代译码。');\n"),
("            radius.Items = {'等待载入案例'};\n            previous_case_rate = NaN;\n",
 "            radius.Items = {'等待载入案例'};\n            previous_case_rate = NaN;\n            previous_case_link = \"\";\n"),
("        if c.bit_rate~=previous_case_rate\n"
 "            rate.Value = c.bit_rate/1e6;\n"
 "            previous_case_rate = c.bit_rate;\n"
 "        end\n",
 "        if c.bit_rate~=previous_case_rate\n"
 "            rate.Value = c.bit_rate/1e6;\n"
 "            previous_case_rate = c.bit_rate;\n"
 "        end\n"
 "        % 调制与编码的初值取自案例；同一案例内在本页的改动保留。\n"
 "        link = uwld_link_settings(r.parameters);\n"
 "        key = link.modulation+\"|\"+link.fec;\n"
 "        if key~=previous_case_link\n"
 "            mode.Value = char(link.modulation);\n"
 "            fec.Value = char(link.fec);\n"
 "            previous_case_link = key;\n"
 "        end\n"),
("                char(x.scope),x.noise_bandwidth_ratio,x.seed);\n",
 "                char(x.scope),x.noise_bandwidth_ratio,x.seed);\n"
 "            if strlength(x.baseband)>0\n"
 "                status.Tooltip = sprintf('%s<BS>n%s',status.Tooltip,x.baseband);\n"
 "            end\n"),
])
