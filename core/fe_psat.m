function p = fe_psat(T)
%FE_PSAT  Saturation pressure of pure water [Pa], Magnus form, T in K.
Tc = T - 273.15;
p  = 610.94*exp(17.625*Tc/(Tc + 243.04));
end
