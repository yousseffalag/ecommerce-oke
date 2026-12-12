import React,{useCallback,useEffect,useRef,useState} from 'react';
import {createRoot} from 'react-dom/client';
import {LayoutDashboard,ReceiptText,Users,Store,ShoppingBag,LogOut,Package,RefreshCw,Check,ChevronRight,PanelLeft,Clock3,LoaderCircle} from 'lucide-react';
import {request,collect,productInfo,displayDate,message} from './cafe';
import {Login,Brand,ErrorBox} from './ui';
import {Menu} from './Menu';
import {Dashboard} from './Dashboard';
import {Orders,Receipt,Directory} from './Records';
import './style.css';

const navigation=[
  ['dashboard','Tableau de bord',LayoutDashboard],['menu','Caisse',ShoppingBag],
  ['orders','Commandes',ReceiptText],['products','Produits',Package],['customers','Clients',Users]
];

export function Workspace({session,logout}){
  const [page,route]=useState('dashboard'),[filter,setFilter]=useState('all'),[drawer,toggle]=useState(false);
  const [data,setData]=useState(null),[loading,wait]=useState(true),[error,fail]=useState(''),[now,tick]=useState(Date.now);
  const [cart,setCart]=useState({}),[customer,setCustomer]=useState('0'),[receipt,open]=useState(null),[notice,notify]=useState('');
  const generation=useRef(0);
  const api=useCallback(async(path,args={})=>{
    try{return await request(path,{...args,token:session.token})}
    catch(err){if(err.status===401)logout(true);throw err}
  },[session,logout]);
  const reload=useCallback(async()=>{
    const id=++generation.current;
    wait(true);fail('');
    try{
      const [products,customers,orders]=await Promise.all([
        collect(api,'products'),collect(api,'customers'),
        collect(api,'orders').catch(err=>{
          if([400,404,405].includes(err.status)){
            throw Object.assign(new Error('Mise à jour des commandes en cours. Réessayez dans quelques minutes.'),{status:503});
          }
          throw err;
        })
      ]);
      if(id!==generation.current)return;
      const menu=products.map(productInfo).sort((a,b)=>a.rank-b.rank||a.name.localeCompare(b.name));
      const clients=new Map(customers.map(c=>[c.id,c.name]));
      setData({products:menu,customers,orders,byId:new Map(menu.map(p=>[p.id,p])),
        client:id=>id===0?'Client de passage':clients.get(id)||'Client #'+id});
    }catch(err){if(id===generation.current)fail(message(err))}
    finally{if(id===generation.current)wait(false)}
  },[api]);
  useEffect(()=>{reload();const t=setInterval(()=>tick(Date.now()),30000);
    return ()=>{clearInterval(t);generation.current++}},[reload]);
  useEffect(()=>{if(notice){const t=setTimeout(()=>notify(''),3000);return ()=>clearTimeout(t)}},[notice]);
  useEffect(()=>{const key=e=>{if(e.key==='Escape')toggle(false)};
    window.addEventListener('keydown',key);return ()=>window.removeEventListener('keydown',key)},[]);
  function go(next,status='all'){
    route(next);setFilter(status);toggle(false);window.scrollTo({top:0});
  }
  function record(order){
    setData(old=>({...old,orders:[order,...old.orders.filter(o=>o.id!==order.id)].sort((a,b)=>b.id-a.id)}));
    open(order);reload();
  }
  const common={...data,api,session,reload,open,notify,go,now};
  const pending=data?.orders.filter(o=>!o.paidAt).length;
  const quantity=Object.values(cart).reduce((s,n)=>s+n,0);
  function title(id){return !session.canWrite&&id==='menu'?'La carte':navigation.find(n=>n[0]===id)[1]}
  return <div className="app">
    {drawer&&<button className="backdrop" onClick={()=>toggle(false)} aria-label="Fermer la navigation"/>}
    <aside className={'sidebar'+(drawer?' visible':'')}>
      <Brand/>
      <nav>{navigation.map(([id,label,Icon],i)=><React.Fragment key={id}>
        {(i===0||i===3)&&<div className="caption">{i?'Gestion':'Service'}</div>}
        <button aria-current={id===page?'page':undefined} onClick={()=>go(id)}><Icon/>{title(id)}
          {id==='orders'&&pending>0&&<span>{pending}</span>}{id==='menu'&&quantity>0&&<span>{quantity}</span>}
        </button>
      </React.Fragment>)}</nav>
      <div className="account">
        <span className="avatar">{session.username[0].toUpperCase()}</span>
        <div><b>{session.username}</b><small>{session.canWrite?'Administrateur':'Lecture seule'}</small></div>
        <button className="plain" title="Déconnexion" aria-label="Déconnexion" onClick={()=>logout(false)}><LogOut/></button>
      </div>
    </aside>
    <div className="workspace">
      <header className="topbar">
        <button className="plain hamburger" onClick={()=>toggle(true)} aria-label="Ouvrir la navigation"><PanelLeft/></button>
        <span className="store"><Store/> Moka Coffee Shop <ChevronRight/></span><strong>{title(page)}</strong>
        <span className="clock"><Clock3/>{displayDate(now,{hour:'2-digit',minute:'2-digit'})}</span>
        <button className="circle" disabled={loading} onClick={reload} title="Actualiser les données" aria-label="Actualiser les données"><RefreshCw className={loading?'spin':''}/></button>
      </header>
      <main className="content">
        {error&&<div className="warn"><ErrorBox text={error}/><button className="text" onClick={reload}>Réessayer</button></div>}
        {!data&&loading&&<div className="loading"><LoaderCircle className="spin"/> Chargement du café…</div>}
        {data&&page==='dashboard'&&<Dashboard {...common}/>}
        {data&&page==='menu'&&<Menu {...common} cart={cart} setCart={setCart} customer={customer} setCustomer={setCustomer} completed={record}/>}
        {data&&page==='orders'&&<Orders key={filter} initial={filter} {...common}/>}
        {data&&['products','customers'].includes(page)&&<Directory key={page} isClient={page==='customers'} {...common}/>}
      </main>
    </div>
    {receipt&&<Receipt order={receipt} close={()=>open(null)} paid={record} {...common}/>}
    {notice&&<div className="toast" role="status"><Check/>{notice}</div>}
  </div>
}

function App(){
  const [session,setSession]=useState(null),[expired,setExpired]=useState(false);
  const logout=useCallback(timedOut=>{setSession(null);setExpired(timedOut)},[]);
  useEffect(()=>{
    if(!session)return;
    const id=setTimeout(()=>logout(true),session.expiresIn*1000);
    return ()=>clearTimeout(id);
  },[session,logout]);
  return session?<Workspace session={session} logout={logout}/>:<Login onLogin={setSession} expired={expired}/>;
}
createRoot(document.getElementById('root')).render(<App/>);
