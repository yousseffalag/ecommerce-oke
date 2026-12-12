import React,{useState,useEffect} from 'react';
import {createRoot} from 'react-dom/client';
import './style.css';

const base=(import.meta.env.VITE_API_URL||'').replace(/\/$/,'');
let accessToken='';
function Login({onLogin,expired}){
  const [busy,setBusy]=useState(false);
  const [error,setError]=useState('');
  const [visible,show]=useState(false);
  async function submit(event){
    event.preventDefault();
    if(busy)return;
    const form=event.currentTarget;
    const fields=new FormData(form);
    setBusy(true);
    setError('');
    try{
      const res=await fetch(base+'/api/customers/auth/login',{
        method:'POST',headers:{'Content-Type':'application/json'},
        body:JSON.stringify({username:fields.get('username').trim(),password:fields.get('password')}),
        credentials:'omit',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(20000)
      });
      if(res.status===401){setError('Identifiant ou mot de passe incorrect.');return}
      if(res.status===429){setError('Trop de tentatives. Réessayez dans une minute.');return}
      if(!res.ok)throw Error();
      const session=await res.json();
      if(!session.token||!session.username||!session.expiresIn)throw Error();
      onLogin(session);
    }catch{
      setError('Connexion impossible. Vérifiez votre réseau et réessayez.');
    }finally{
      form.elements.namedItem('password').value='';
      setBusy(false);
    }
  }
  return <div className="login">
    <div className="login-art"><span className="eyebrow">COMMERCE · GESTION</span><h1>Les opérations du jour, en un seul endroit.</h1><p>Clients, catalogue et facturation réunis dans un espace simple.</p><div className="art-orbit">C<span>•</span></div></div>
    <form className="login-card" onSubmit={submit}>
      <div className="brand-mark">C</div>
      <span className="eyebrow">BIENVENUE SUR COMPTOIR</span>
      <h2>Connectez-vous</h2>
      {expired&&!error&&<p role="status">Votre session a expiré. Reconnectez-vous.</p>}
      <label>Nom d’utilisateur
        <input name="username" autoComplete="username" autoCapitalize="none" spellCheck={false} required maxLength={64}/>
      </label>
      <div className="password-field">
        <label htmlFor="password">Mot de passe</label>
        <input id="password" name="password" type={visible?'text':'password'} autoComplete="current-password" required maxLength={128}/>
        <button type="button" onClick={()=>show(!visible)} aria-controls="password">{visible?'Masquer':'Afficher'}</button>
      </div>
      {error&&<div className="alert" role="alert">{error}</div>}
      <button type="submit" className="primary wide" disabled={busy}>{busy?'Connexion…':'Se connecter'} <span>→</span></button>
    </form>
  </div>
}

async function api(path,data,signal){const res=await fetch(base+path,{signal,headers:{...(accessToken?{Authorization:`Bearer ${accessToken}`}:{ }),...(data===undefined?{}:{'Content-Type':'application/json'})},...(data===undefined?{}:{method:'POST',body:JSON.stringify(data)})});if(!res.ok)throw Error(res.status===401?'Session expirée. Reconnectez-vous.':res.status===403?'Votre compte ne possède pas le droit nécessaire.':`La demande a échoué (HTTP ${res.status}).`);const body=await res.text();return body?JSON.parse(body):null}const money=n=>Number(n||0).toLocaleString('fr-MA',{style:'currency',currency:'MAD'});
function Catalog({products,canWrite}){const resource=products?'products':'customers';const [page,setPage]=useState(0),[result,setResult]=useState(null),[error,setError]=useState(''),[refresh,reload]=useState(0),[busy,setBusy]=useState(false);useEffect(()=>{const c=new AbortController();setResult(null);setError('');api('/api/'+resource+'?size=12&page='+page,undefined,c.signal).then(setResult).catch(e=>{if(!c.signal.aborted)setError(e.message)});return()=>c.abort()},[page,refresh,resource]);async function save(e){e.preventDefault();const form=e.currentTarget;const data=Object.fromEntries(new FormData(form));if(products){data.price=Number(data.price);data.quantity=Number(data.quantity)}setBusy(true);setError('');try{await api('/api/'+resource,data);form.reset();setPage(0);reload(x=>x+1)}catch(e){setError(e.message)}finally{setBusy(false)}}return <>{canWrite&&<section className="panel"><div className="section-title"><div><span className="eyebrow">GESTION</span><h2>{products?'Ajouter un produit':'Ajouter un client'}</h2></div><span className="section-icon">＋</span></div><form className="entry-form" onSubmit={save}><label>Nom<input name="name" required maxLength="160" placeholder={products?'Ex. Café Atlas':'Ex. Samira El Amrani'}/></label>{products?<><label>Prix (MAD)<input name="price" type="number" min="0" step=".01" required placeholder="0,00"/></label><label>Stock<input name="quantity" type="number" min="0" required placeholder="0"/></label></>:<label>E-mail<input name="email" type="email" required placeholder="demo@example.com"/></label>}<button className="primary" disabled={busy}>{busy?'Enregistrement…':'Enregistrer'} <span>→</span></button></form></section>}<section className="panel"><div className="section-title"><div><span className="eyebrow">VOTRE ESPACE</span><h2>{products?'Catalogue produits':'Répertoire clients'}</h2></div>{result&&<span className="count">{result.page.totalElements} entrée(s)</span>}</div>{error&&<p role="alert" className="alert">{error}</p>}{result?<><div className="table-wrap"><table><thead><tr>{['Identifiant','Nom',...(products?['Prix','Stock']:['E-mail'])].map(h=><th key={h}>{h}</th>)}</tr></thead><tbody>{result._embedded?.[resource]?.map(row=><tr key={row.id}><td className="muted">{String(row.id).slice(0,8)}</td><td className="strong">{row.name}</td>{products?<><td>{money(row.price)}</td><td><span className={`stock ${row.quantity<5?'low':''}`}>{row.quantity} en stock</span></td></>:<td>{row.email}</td>}</tr>)}</tbody></table></div>{!result.page.totalElements&&<p className="empty">Aucune entrée pour le moment.{canWrite?' Ajoutez votre première fiche ci-dessus.':''}</p>}<footer><button className="secondary" disabled={!page} onClick={()=>setPage(page-1)}>← Précédent</button><span>Page {page+1} sur {Math.max(1,result.page.totalPages)}</span><button className="secondary" disabled={page+1>=result.page.totalPages} onClick={()=>setPage(page+1)}>Suivant →</button></footer></>:!error&&<p>Chargement…</p>}</section></>}
async function options(resource,signal){const rows=[];let page=0;while(true){const r=await api('/api/'+resource+'?size=100&page='+page,undefined,signal);rows.push(...(r._embedded?.[resource]||[]));if(++page>=r.page.totalPages)return rows}}
function Bills({canWrite}){const [bill,show]=useState(null),[error,fail]=useState(''),[busy,lock]=useState(false),[lines,resize]=useState([0]),[choices,setChoices]=useState([[],[]]);useEffect(()=>{const c=new AbortController();Promise.all(['customers','products'].map(r=>options(r,c.signal))).then(setChoices).catch(e=>{if(!c.signal.aborted)fail(e.message)});return()=>c.abort()},[]);async function run(action){lock(true);fail('');try{show(await action())}catch(e){fail(e.message)}finally{lock(false)}}function create(e){e.preventDefault();const f=new FormData(e.currentTarget);run(()=>api('/bills',{customerId:Number(f.get('customer')),items:f.getAll('product').map((id,i)=>({productId:id,quantity:Number(f.getAll('qty')[i])}))}))}return <>{error&&<p className="alert" role="alert">{error}</p>}<section className="panel"><div className="section-title"><div><span className="eyebrow">SUIVI</span><h2>Retrouver une facture</h2></div></div><form className="entry-form" onSubmit={e=>{e.preventDefault();const id=new FormData(e.currentTarget).get('id');run(()=>api('/bills/'+id))}}><label>Numéro de facture<input name="id" required pattern="[1-9][0-9]*" placeholder="Ex. 1042"/></label><button className="primary" disabled={busy}>Consulter <span>→</span></button></form></section>{bill&&<section className="panel"><div className="section-title"><div><span className="eyebrow">FACTURE Nº {bill.id}</span><h2>{bill.customer?.name||'Client'}</h2></div><span className={`status ${bill.paidAt?'paid':''}`}>{bill.paidAt?'Payée':'À régler'}</span></div><div className="bill-lines">{bill.productItems?.map(i=><div key={i.id}><span>{i.product?.name||i.productId} <small>· {i.quantity} × {money(i.unitPrice)}</small></span><b>{money(i.quantity*i.unitPrice)}</b></div>)}</div><div className="bill-total"><span>Total facture</span><strong>{money(bill.productItems.reduce((s,i)=>s+i.quantity*i.unitPrice,0))}</strong>{canWrite&&!bill.paidAt&&<button className="primary" disabled={busy} onClick={()=>run(async()=>{const p=await api('/bills/'+bill.id+'/payments',{});return {...bill,paidAt:p.paidAt}})}>Marquer payée</button>}</div></section>}{canWrite&&<section className="panel"><div className="section-title"><div><span className="eyebrow">NOUVELLE VENTE</span><h2>Créer une facture</h2></div></div><form className="bill-form" onSubmit={create}><label>Client<select required name="customer"><option value="">Choisir un client</option>{choices[0].map(c=><option key={c.id} value={c.id}>{c.name}</option>)}</select></label>{lines.map(k=><div className="line" key={k}><label>Produit<select name="product" required><option value="">Choisir un produit</option>{choices[1].map(p=><option key={p.id} value={p.id}>{p.name} · {money(p.price)}</option>)}</select></label><label>Quantité<input required type="number" min="1" defaultValue="1" name="qty"/></label><button className="secondary" type="button" disabled={lines.length===1} onClick={()=>resize(lines.filter(i=>i!==k))}>Retirer</button></div>)}<div className="form-actions"><button className="secondary" type="button" onClick={()=>resize([...lines,Math.max(...lines)+1])}>＋ Ajouter une ligne</button><button className="primary" disabled={busy}>Créer la facture <span>→</span></button></div></form></section>}</>}
function Dashboard({navigate,canWrite}){const [stats,setStats]=useState(null);useEffect(()=>{const c=new AbortController();Promise.all(['customers','products'].map(r=>options(r,c.signal))).then(([customers,products])=>setStats({customers:customers.length,products:products.length,stock:products.reduce((n,p)=>n+Number(p.quantity||0),0)})).catch(()=>{});return()=>c.abort()},[]);return <><div className="welcome"><div><span className="eyebrow">VOTRE ACTIVITÉ</span><h2>Tout est en ordre ?</h2><p>Un aperçu rapide de votre activité commerciale.</p></div><button className="primary" onClick={()=>navigate('Factures')}>{canWrite?'＋ Nouvelle facture':'Consulter les factures'}</button></div><div className="stats"><button onClick={()=>navigate('Clients')} className="stat-card"><span className="stat-icon coral">♙</span><span className="stat-label">Clients</span><strong>{stats?.customers??'—'}</strong><small>Voir le répertoire →</small></button><button onClick={()=>navigate('Produits')} className="stat-card"><span className="stat-icon green">▦</span><span className="stat-label">Produits</span><strong>{stats?.products??'—'}</strong><small>Gérer le catalogue →</small></button><button onClick={()=>navigate('Produits')} className="stat-card"><span className="stat-icon gold">◷</span><span className="stat-label">Unités en stock</span><strong>{stats?.stock??'—'}</strong><small>Consulter le stock →</small></button></div><section className="panel quick"><span className="eyebrow">ACCÈS RAPIDE</span><h2>Que souhaitez-vous faire ?</h2><div className="quick-links"><button onClick={()=>navigate('Factures')}>{canWrite?'Créer ou retrouver une facture':'Retrouver une facture'} <span>→</span></button><button onClick={()=>navigate('Clients')}>{canWrite?'Ajouter un nouveau client':'Voir les clients'} <span>→</span></button><button onClick={()=>navigate('Produits')}>{canWrite?'Mettre à jour le catalogue':'Voir le catalogue'} <span>→</span></button></div></section></>}
function App(){
  const [session,setSession]=useState(null);
  const [expired,setExpired]=useState(false);
  const [tab,go]=useState('Accueil');
  function logout(timedOut=false){
    accessToken='';
    setSession(null);
    setExpired(timedOut);
    go('Accueil');
  }
  function login(next){
    accessToken=next.token;
    setExpired(false);
    setSession(next);
  }
  useEffect(()=>{
    if(!session)return;
    const timer=setTimeout(()=>logout(true),session.expiresIn*1000);
    return ()=>clearTimeout(timer);
  },[session]);
  if(!session)return <Login onLogin={login} expired={expired}/>;
  const {username:user,canWrite}=session;
  const tabs=['Accueil','Factures','Clients','Produits'];
  return <div className="app-shell"><aside className="sidebar"><div className="brand"><span className="brand-mark">C</span><span>comptoir<small>ESPACE DE GESTION</small></span></div><span className="nav-label">MENU PRINCIPAL</span><nav>{tabs.map((t,i)=><button className={tab===t?'active':''} key={t} onClick={()=>go(t)}><span>{['⌂','▤','♙','▦'][i]}</span>{t}{tab===t&&<i/>}</button>)}</nav><div className="side-bottom"><div className="side-user"><div className="avatar">{String(user).slice(0,1).toUpperCase()}</div><span>{user}<small>{canWrite?'Administrateur':'Lecture seule'}</small></span></div><button className="logout" onClick={()=>logout()}>↪ Déconnexion</button></div></aside><div className="workspace"><header className="topbar"><span>Comptoir <b>/ {tab}</b></span><span className="online"><i/> Espace sécurisé</span></header><main><div className="page-heading"><div><span className="eyebrow">ESPACE COMMERCIAL</span><h1>{tab==='Accueil'?'Bonjour, '+user:tab}</h1><p>{tab==='Accueil'?'Voici le résumé de votre activité.':tab==='Factures'?'Gérez vos ventes et paiements.':tab==='Clients'?'Retrouvez et gérez vos clients.':'Suivez vos produits et votre stock.'}</p></div>{tab==='Accueil'&&<span className="date-pill">● Activité en direct</span>}</div>{tab==='Accueil'?<Dashboard navigate={go} canWrite={canWrite}/>:tab==='Factures'?<Bills canWrite={canWrite}/>:<Catalog canWrite={canWrite} key={tab} products={tab==='Produits'}/>}</main><footer className="app-footer">Comptoir <span>·</span> Gestion commerciale</footer></div></div>}createRoot(document.querySelector('#root')).render(<App/>);
