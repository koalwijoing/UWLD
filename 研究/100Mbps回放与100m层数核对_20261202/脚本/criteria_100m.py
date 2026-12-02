"""分步相位屏判据：用平台的 Nikishov 谱（uwld_wave.m refractivePSD，各向同性、屏归一化），
算每步与全程的平面波 Rytov 方差、每屏 r0、全程相干半径 rho0、长期光斑半径，
并与网格（0.2 m 窗口，288 与 576 点）比较。相位用真空波数 k0，衍射用水中波数 km，与平台一致。
深海假设参数：450 nm、束腰 50 mm、eps=1e-6、nu=1e-6、omega=-3。"""
import numpy as np
from scipy.optimize import brentq
from scipy.special import j0

lam, nw, W0 = 450e-9, 1.333, 0.05
eps, nu, omega = 1e-6, 1e-6, -3.0
k0, km = 2 * np.pi / lam, 2 * np.pi * nw / lam
window = 0.2
k = np.logspace(-10, 6, 32769)                         # 与平台 matchedSpectrum 相同的积分网格


def psd(chi):
    eta = (nu ** 3 / eps) ** 0.25
    e = k * eta
    d = 8.284 * e ** (4 / 3) + 12.978 * e ** 2
    mix = np.exp(-0.01863 * d) + np.exp(-0.00019 * d) / omega ** 2 - 2 * np.exp(-0.00941 * d) / omega
    return 0.388e-8 * eps ** (-1 / 3) * chi * k ** (-11 / 3) * (1 + 2.35 * e ** (2 / 3)) * mix


def dphi(phi, dz, r):                                   # 厚 dz 的一层的相位结构函数 (rad^2)
    return 8 * np.pi ** 2 * k0 ** 2 * dz * np.trapezoid(k * phi * (1 - j0(k * r)), k)


def rytov(phi, dz):                                     # 厚 dz 的平面波弱起伏光强方差
    x = k ** 2 * dz / km
    g = np.where(x < 1e-3, x ** 2 / 6 - x ** 4 / 120, 1 - np.sin(x) / np.maximum(x, 1e-300))
    return 8 * np.pi ** 2 * k0 ** 2 * dz * np.trapezoid(k * phi * g, k)


def radius(phi, dz, level):                             # 结构函数达到 level 的间距
    f = lambda r: dphi(phi, dz, r) - level
    return brentq(f, 1e-7, 50.0) if f(50.0) > 0 else np.inf


for L in [100.0, 200.0]:
    zr = np.pi * nw * W0 ** 2 / lam
    WL = W0 * np.hypot(1, L / zr)
    print(f"=== L={L:g} m: Rayleigh range {zr:.0f} m, no-turbulence beam radius {WL*1e3:.4f} mm; "
          f"capture fraction r<=25 mm {1-np.exp(-2*(0.025/WL)**2):.4f}, r<=50 mm {1-np.exp(-2*(0.05/WL)**2):.4f}")
    for grid in [288, 576]:
        dx = window / grid
        print(f"    grid {grid}: dx={dx*1e3:.3f} mm, Nyquist angle {lam/nw/(2*dx)*1e3:.3f} mrad, "
              f"transfer-function limit per step N*dx^2/lambda_m = {grid*dx**2/(lam/nw):.0f} m")
    for chi in [4e-6, 1e-6, 1e-7, 1e-8, 1e-9]:
        phi = psd(chi)
        s_total = rytov(phi, L)
        rho0 = radius(phi, L, 2.0)                      # 互相干函数降到 1/e 的间距
        wlt = np.hypot(WL, 2 * L / (km * rho0))         # 长期光斑 1/e^2 半径
        print(f"chiT={chi:.0e}: total Rytov {s_total:.3g}; rho0 {rho0*1e3:.3g} mm "
              f"(= {rho0/(window/288):.2g} dx at 288, {rho0/(window/576):.2g} dx at 576); "
              f"long-term spot radius {wlt*1e3:.3g} mm; window for +/-2 W_LT {4*wlt:.3g} m; "
              f"grid for dx=rho0/2 over that window N~{4*wlt/(rho0/2):.3g}; "
              f"long-term capture r<=25 mm {1-np.exp(-2*(0.025/wlt)**2):.3f}, r<=50 mm {1-np.exp(-2*(0.05/wlt)**2):.3f}")
        for layers in [20, 40, 80, 160]:
            dz = L / layers
            r0 = radius(phi, dz, 6.88)
            s = rytov(phi, dz)
            print(f"   {layers:3d} layers (dz={dz:.3g} m): step Rytov {s:.3g}; screen r0 {r0*1e3:.3g} mm "
                  f"= {r0/(window/288):.3g} dx at 288")
