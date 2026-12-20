-- SASA MARKET : publication gratuite sans limite + annonces "À la une"
alter table public.ads add column if not exists featured_until timestamptz;
alter table public.ads add column if not exists feature_req boolean not null default false;
insert into public.settings(key,value) values('feature_price',500),('feature_days',7) on conflict (key) do nothing;

-- Frais de publication à 0 = gratuit sans limite
update public.settings set value=0 where key='ad_fee';
-- Publier les annonces restées en attente de paiement pendant les tests
update public.ads set status='ok', fee_status='gratuit' where status='attente_paiement';

create or replace function public.price_ad() returns trigger language plpgsql security definer set search_path=public as $$
declare d numeric; f numeric; c timestamptz;
begin
  if is_admin() then return new; end if;
  new.featured_until:=null; new.feature_req:=false;
  select value into f from settings where key='ad_fee';
  if coalesce(f,0)=0 then new.status:='ok'; new.fee_status:='gratuit'; return new; end if;
  select value into d from settings where key='free_days';
  select created_at into c from profiles where id=new.seller_id;
  if now() < c + make_interval(days => coalesce(d,30)::int) then
    new.status:='ok'; new.fee_status:='gratuit';
  else
    new.status:='attente_paiement'; new.fee_status:='a_payer';
  end if;
  return new;
end $$;

create or replace function public.guard_ad() returns trigger language plpgsql security definer set search_path=public as $$
begin
  if auth.uid() is not null and not is_admin()
     and (new.status is distinct from old.status
          or new.fee_status is distinct from old.fee_status
          or new.featured_until is distinct from old.featured_until) then
    raise exception 'Modification interdite';
  end if;
  return new;
end $$;
