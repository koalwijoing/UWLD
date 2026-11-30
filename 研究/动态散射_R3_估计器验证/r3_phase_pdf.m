function pdf = r3_phase_pdf(inc,v,sphere)
mu=min(1,max(-1,sum(v.*inc,2)));
j=discretize(mu,[-Inf;sphere.cdf_mu(2:end-1);Inf]);
pp=diff(sphere.unique_cdf)./(2*pi*diff(sphere.cdf_mu)); pdf=pp(j);
end
